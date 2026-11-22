# Farms, roads and the human economy (Phases 23–28, umbrella note)

Goal (owner request, 2026-11-19):
- Farms near castles, close enough that the castle's people come out to fight for the farmers when a farm is attacked.
- Roads between castles and farms that people travel on.
- Farms hold different animals and crops; a dragon can eat them.
- Farmers go through a cycle: plough, plant, water, harvest.
- Farm animals give goods: cows are milked, chickens lay eggs, pigs give meat; sheep and goats too.
- Each farm has a store that its farmers fill, so that later human players and NPCs can buy and sell.
- End goal (later, not planned in detail here): an economy for the human side, where a human player builds castles, farms, barracks and more to raise soldiers against the dragons.

Owner choices (2026-11-19):
- **Farms regrow the castle.** A castle whose soldiers are all dead is no longer a ruin for good while one of its farms still has farmers: the farms slowly send new soldiers until the garrison is back. Only a castle *and* all its farms emptied is a ruin for good. This changes Phase 20's "cleared castle" rule (decision 9 below).
- **Dragons:** eat farm animals and ripe crops; break into the farm store and eat its food; every elemental attack (fire, frost, water, rock) damages every building, castles' and farms' alike.
- **Plan depth:** farms, roads, animals, crops, farmers and stores are numbered phases (23–28). Money, trade and building are a backlog outline, planned in detail later.

This note holds the shape of the whole feature and the decisions that span phases. Each phase adds an "As built" section here (or its own note when one gets large) when it starts.

## Phases

| Phase | What |
|---|---|
| 23 | Farm sites and buildings: `FarmSites` beside castles, `FarmDef`, layout (yard, house, barn, pens, well, fields), meshes, collision, flora skip |
| 24 | Roads: a seeded road net (castle ↔ its farms, castle ↔ neighbour castles), routed over the terrain shape, drawn as ribbons |
| 25 | Farm animals: cow, pig, chicken, sheep, tame goat in pens; produce (milk, eggs, wool); meat when killed; saved and synced |
| 26 | Crops and farmers: `CropDef`, field plots with a growth cycle, `FarmerBrain` (plough, plant, water, harvest, milk, gather eggs); off-screen progress |
| 27 | Farm store and broken farms: goods as data, a store per farm filled by farmers; buildings with health; a dragon breaks the barn and eats the store |
| 28 | Defending farms, travel and regrowth: farm alarm brings the castle out along the road; farmers carry goods to the castle by road; farms refill a castle's garrison |

Order matters:
- Sites (23) before roads (24): roads join farms and castles.
- Animals (25) before farmers (26): the farmer's cycle includes milking and gathering eggs.
- The store (27) needs goods from both animals and crops.
- Defence and regrowth (28) need roads to walk and the store's goods to carry.

## What is reused

- **Sites from the seed, never sent or saved:** `CastleSites` (`src/world/castle_sites.gd`): hashed cells, `TerrainShape.height_at` bump tests, a cache worked out on every machine, `covering`/`touching` for flora.
- **Buildings = castle segments:** `CastleSegment` boxes, `CastleMeshes`-style flat-shaded meshes, box collision on the terrain layer, `CastleWalls` health, `CastleStrike` hit tests, rubble swap, the `EntitySync` castle record.
- **People and animals = creatures:** `Creature`, `FaunaSim`, `CreatureBrain`, `FaunaService` roster and states, `CreatureView`. Farmers are `HumanDef`s (no weapon to speak of, low morale). Pen animals use `TameBrain` (the stable's), kept in a pen instead of a courtyard.
- **Counts until a player is near:** `CastleGarrison` / `GarrisonService` (spawn within 600 m of a player, fold back past 900 m). A farm 150–350 m from its castle is inside the same bubble, so a player at a farm also wakes the castle.
- **Food:** `FoodDef` / `FoodItems` (meat, berries on the ground); corpses give meat.
- **Off-screen time:** `WorldClock` deadlines and rule classes that work out state from elapsed time (as `RaidRules.settle`, castle regrowth).

## Decisions

1. **Farm sites belong to a castle.**
   - Each castle site (every style) gets 1–3 farm sites, hashed from the seed and the castle id: `FarmDef.per_castle`, by style.
   - A farm stands 150–350 m from the castle's middle (open ground between, so the garrison can run there), on the plains, forest or coast biome, ≥ 4 m above sea, on a flat spot (the castle bump test over the farm yard), ≥ 60 m from other farms and ≥ 400 m from species nests and lairs (as castles).
   - A farm id is `<castle id>/<n>`. A farm without its castle never exists, so a castle cell's work-out also makes its farms (cheap: a few bump tests).
2. **Farm layout.**
   - A yard on an earth terrace behind a dry-stone wall (as the castle's plinth; up to 6 m on its low side, see "As built"): farmhouse, barn (the store), well, and one pen per animal kind the farm keeps, all wooden fenced.
   - Fields lie round the yard, draped on the terrain (no plinth), in plots of ~8 × 8 m; a field must slope < ~15°. Plots that fail are left out.
   - `FarmDef` (`content/farms/*.tres`): yard size, buildings, pens (animal kind → head count), field plot count and crop weights, biome weights, farmer count. Styles to start: `farm` (mixed), `dairy` (cows, goats), `grain` (mostly fields, chickens). Adding a style needs no code.
3. **Buildings are segments, wood is a ratio.**
   - Farm buildings and fences are `CastleSegment`-like boxes with health. New `AbilityDef.wood_ratio` beside `stone_ratio`: fire 2.0 (wood burns), frost 0.6, water 0.4, rock spit 1.5, catapult stone 1.5, arrow 0.
   - Owner choice: **every elemental attack damages every building** — no ability that is an element has a 0 ratio for stone or wood. (Today water 0.3 and frost 0.6 on stone already do; this is a rule for new abilities too, checked in `AbilityDef.problems()`.)
   - Claws break buildings (`FarmDef.claw_ratio`). A broken fence lets the animals out (they go wild and bolt).
4. **Roads.**
   - **Ribbons, not terrain edits.** A road is a polyline; its mesh is a flat-shaded strip ~3 m wide laid just over `TerrainShape` heights, built per area in draw range (as built: 2.6–3.4 m, 8 cm over, with sunk verges; see "As built — Phase 24", task 3). The generator is not changed (`GENERATOR_VERSION` stays 1) and nothing is saved or sent.
   - **The net:** each castle to each of its farms; castles within 4 km to each other when no third castle is nearer to both (the relative neighbourhood graph; Phase 24 replaced the planned "two nearest", see "As built — Phase 24"). An edge is kept once, keyed by the two ids in order, and can be worked out from either end on any machine.
   - **Routing:** A* over a coarse grid (8 m) on `TerrainShape.height_at`: cost rises steeply with slope, water deeper than 0.5 m is closed (no bridges in Phase 24), castle and farm footprints closed except their gates. Smoothed and cached per edge. No route within a cost cap → no road.
   - Flora skips road strips (as castle footprints). Digging under a road leaves the ribbon floating there: the road view hides strip pieces whose ground was edited (the edit log is known on every machine).
   - Humans walking a road follow its polyline (`RoadFollow`), and go faster on it (`road_speed` ratio 1.2).
5. **Farm animals are fauna.**
   - New `FaunaDef`s: `cow`, `pig`, `chicken`, `sheep`; a tame goat reuses `goat` with a pen. Chickens need a small bird body (two legs, wings that flap but do not fly far); the rest are four-legged bodies with new features (udder, wool, snout, horns as now).
   - Pen animals are counts per farm until a player is near (as a stable's horses), spawned in their pen with `TameBrain` keeping them there, bolting inside it when a dragon comes.
   - **Produce is data:** `FaunaDef.produce` (a good id), `produce_every` (in-game hours) and `produce_by` (`farmer`: milked/sheared by a farmer; `self`: an egg left in the coop). Pigs give nothing but meat.
   - Killed, they leave meat corpses like wild animals (new foods: `beef`, `pork`, `mutton`, `chicken_meat`) and XP by the mass rule. A farm animal killed is struck off the farm's count.
6. **Crops are plots with a state.**
   - `CropDef` (`content/crops/*.tres`): stages (ploughed → sown → sprouting → growing → ripe), hours per stage, water needed per stage, yield (a good id and amount), look (colours, heights), and the `FoodDef` a dragon gets by eating it ripe. Start with wheat, barley, cabbage, carrots, turnips.
   - A plot's state is server state per farm: crop, stage, `stage_at` (clock), watered, and is saved and synced (decision 10).
   - **The cycle:** a farmer ploughs an empty plot, sows the farm's chosen crop, waters it (bucket from the well) each stage that needs it, and harvests when ripe into the store; a plot not watered stops growing (it waits; it does not die in this phase). Ripe crops left unharvested for 2 days spoil back to ploughed.
   - **Off-screen:** with no player near, `FieldRules.advance(plot, clock, farmers)` works the same cycle out from elapsed time and how many farmers the farm has, so a farm visited after days is as far along as if it had been watched.
   - A dragon eats a ripe (or growing, for less) plot by biting it: the plot goes back to ploughed and the dragon gets the crop's food.
   - Plants are drawn as instanced low-poly clumps per plot (a `MultiMesh` per farm per crop stage), built in draw range.
7. **Farmers.**
   - `content/humans/farmer.tres`: low health, no armour, pitchfork (a weak melee strike), low morale (flees from a dragon unless it is a hatchling).
   - `FarmerBrain` picks the next job from the farm's state: urgent first (harvest ripe, water dry), then animals (milk, shear, gather eggs), then plough and sow; walks there, works a few seconds with a pose, carries the result to the barn. At night they sleep in the house (not spawned).
   - Farmer counts per farm, like a garrison (saved, regrowth).
8. **The farm store.**
   - New content kind `goods` (`GoodDef`): id, name, look, stack weight, and an optional `food` (a `FoodDef` id) when a dragon can eat it. Milk, eggs, wool, wheat, barley, cabbage, carrots, turnips, beef, pork, mutton, chicken meat.
   - `FarmStore` (plain): good id → count, with a capacity from `FarmDef`. Farmers add to it; in Phase 28 they carry some to the castle (whose store feeds its soldiers, a hook for the economy later).
   - **Raided by a dragon:** the barn is a building; once it is broken (or the dragon is inside its door), the dragon can bite the store: each bite takes one stack of the most filling edible good and eats it (the food goes through `FeedRules` like any food). Non-food goods (wool) can't be eaten.
   - The store is the economy's seed: buying and selling come later (backlog), but goods, counts and saves are built now.
9. **Defence and regrowth.**
   - **Alarm:** a farmer or animal that sees a dragon raises the farm's alarm; the farmers run for the house or the castle by road; the castle hears it (as the castle's own alarm) and sends a sally party (`RaidRules`-like party picker, a home guard stays) along the road to the farm; they fight there and march back when the dragon is gone. Off-screen a dragon cannot attack a farm (only players are at farms), so there is no off-screen farm fight.
   - **Farms regrow the castle (owner choice, replaces Phase 20 decision 9's "ruin for good"):** a castle with no soldier left but a farm with farmers is *empty*, not cleared. Each in-game day each farm with ≥ 2 farmers sends one new soldier (footmen and archers first, riders and knights only once the castle has a group of 4 again), walking the road; a soldier reaching the castle adds to its count. The farmers themselves regrow one a day per farm with ≥ 2 left, up to its size. A castle and all its farms emptied is a ruin for good (cleared XP then), and raids from it stop.
   - The farm's animals regrow from the herd: one head a day per pen with ≥ 2 of its kind.
10. **Saves.**
    - New `farms.json` kind in `WorldSave` and `SaveMigrations.STEPS`, only differences from the seed per farm id: farmer and animal counts, plot states (stage, crop, `stage_at`, watered), the store, building damage, regrowth clocks. A missing file means every farm is untouched (fields at their seeded starting stages).
    - `castles.json` gets the "empty but held by farms" state; the Phase 20 `cleared` flag keeps its meaning (a ruin for good) and a migration checks old cleared castles: their farms are emptied too, so old worlds stay as they were.
11. **Network.**
    - Farm sites and roads are known on every machine. A farm's state record (counts, plot stages, store totals, building damage), versioned, the `EntitySync` way, within 1.5 km, sent on change. Plots change at most a few times an in-game hour, so the record is small and rare.
    - Farmers and animals go through the fauna roster and states.

## Performance budget

- **Live creatures:** farmers count under the 60 live humans cap; pen animals get their own cap (~80 live near players). Each ≤ 4 µs a tick.
- **Fields:** plots are drawn as one `MultiMesh` per farm and stage; no per-plant nodes. Plot state ticks once a second on the server, only for farms within 900 m of a player; the rest are worked out from elapsed time when next needed.
- **Roads:** routed once per edge (A* on 8 m cells, budget ≤ 20 ms per edge, spread over frames on a worker as flora is), cached; ribbon meshes per area in draw range only.
- The frame (8 ms avg) and server (`perf_full` < 60 ms/s) budgets in `DECISIONS.md` must still hold; `perf_server` gets a farm in range in Phase 26.

## Testing

- Unit tests for every rule class: `FarmSites`, `FarmLayout`, `RoadNet` / `RoadRoute`, produce timers, `FieldRules` (cycle, watering, spoil, off-screen advance), `FarmerBrain` job choice, `FarmStore`, farm regrowth and the castle's "empty but held" rule, the save migration.
- Scenarios: `farm` (sites, buildings, flora), `road` (a road joins a castle and its farms, walkable, no plants on it), `farm_animals` (pens, produce, eat a cow), `crops` (a farmer works a plot through the cycle; a dragon eats a ripe one), `farm_store` (break the barn, eat the store), `farm_defence` (alarm, the castle sallies by road), `castle_refill` (clear a castle; farms send soldiers back).
- `Scenario.wants_farms()` (off by default), as `wants_castles()`, keeps older scenarios as they are.
- Console with each phase: `farms`, `tpfarm`, `farm info`, `roads`, `tproad`, `farm animals`, `field <plot> <stage>`, `field grow <hours>`, `store`, `store add`, `farm alarm`, `farm regrow`.
- Quick checks per task (`tools/check.sh <scenarios>`, plus `mp` when networking changes); the full check at each phase's end.

## Economy outline (planned from Phase 29 in `docs/design/economy.md`)

The order the owner's end goal suggests, each a phase or more once planned:

1. **Coin and prices:** a coin good; each store prices goods by its supply and the castle's needs.
2. **Trade:** a human player buys and sells at a farm's store or a castle's market (a trade screen); NPC carters carry goods between castles by road.
3. **Castle needs:** soldiers eat from the castle store; a castle short of food regrows slower (the farms then matter for war, not only for show).
4. **Building:** a human player places a farm, barracks, wall or castle from a blueprint on flat ground, paid in goods and coin; builders (NPCs) put it up over time. Player-built sites are saved, not seeded.
5. **Barracks and recruiting:** a barracks trains soldiers from coin, food and time; a human player leads or sends them against dragons and their nests.

## As built — Phase 23

### Task 1: `FarmSites` (2026-11-19)

- `src/world/farm_sites.gd` (rules) and `src/world/farm_site.gd` (one farm). `World.farm_sites()` makes it on first use over `World.castle_sites()`; a castle's farms are worked out on first ask (`farms_of`), ~2.3 ms a castle.
- **How many:** new `CastleDef` "Farms" group, `farms_min`/`farms_max` (castle 2–3, fort 1–2; at most `FarmSites.MAX_FARMS` 3, checked in `problems()`). The count is drawn from the castle's cell hash, so it does not wait for `FarmDef` (task 2).
- **Spots:** 7 rings (150–350 m) × 28 spokes round the castle's middle, each ring turned half a spoke, from a seeded start angle. A spot passes when: no other castle is within its own distance + `MARGIN` 120 m (so two castles' farms never crowd); no cave mouth; a biome some castle style is built in (`FarmSites.build_biomes`, the castles' for now); ≥ 400 m from species nests; a 5 × 5 ground grid over the turned 32 m yard all ≥ 4 m over the sea and rising ≤ 6 m; no water over 0.5 m deep on the straight way to the castle (every 16 m); no lair within 400 m (`CastleSites.lair_near`, now public with a clearance).
- **Picking:** flattest first (ties: nearer), each ≥ `APART` 120 m from the farms already taken (fields need room), up to the count. A castle may get fewer, or none, where the ground allows no more.
- **The yard is a terrace:** the hills are steep (the flattest of 196 spots still rises a few metres over 32 m), so the yard is an earth terrace behind a dry-stone wall, its top 0.2 m over the highest ground (`base`), up to 6 m tall on its low side. A 4 m limit found only 4 farms round 21 castles; 8 m found 40 but walls that tall look like a fort.
- **A farm:** `id` "<castle id>/<index>" (the save and network key), `castle_id`, `index`, `centre` (on the terrace top), `yaw` (its front, local −z, faces the castle: `FarmSite.yaw_facing`), `footprint` 32, `ground_low`/`ground_high`, `base`, `biome`, `distance`, `layout_seed`. `transform()`, `to_local()` and `covers()` work as `CastleSite`'s.
- **Queries:** `farms_of(castle)`, `by_id`, `near(from, radius)` (nearest first), `nearest`, `touching(rect, margin)` (for flora, task 3), `covering(x, z, margin)` (only farms worked out). `rejected` counts why spots failed (seed 1: wet, bump, cave mouth and biome in about equal parts).
- Seed 1, 7 × 7 cells round the middle: 28 farms round 21 castles; 18 castles have at least one. The fort `-1_0` (the one nearest the start, used by many scenarios) has 1.
- Test: `tests/unit/test_farm_sites.gd`.

### Task 2: `FarmDef` and `FarmLayout` (2026-11-19)

- `FarmDef` (`src/world/farm_def.gd`, content kind `farms`): see `docs/ADDING_CONTENT.md`. Three styles:
  - `farm`: 3 cows, 4 pigs, 10 chickens; 10 plots (wheat 2, cabbage, carrot, turnip 1); 3 farmers; plains 3, forest 2, coast 2.
  - `dairy`: 6 cows, 5 goats, 6 sheep, a 14 m barn; 4 plots (barley, turnip); 3 farmers; forest 2, plains 1, coast 1.
  - `grain`: 14 chickens, 3 pigs, a 14 × 9 m barn 5.5 m high; 18 plots (wheat 3, barley 2); 4 farmers; plains 3, coast 1, forest 0.5.
  - Seed 1, 7 × 7 cells: 13 farm, 9 dairy, 6 grain.
- `FarmSites` now takes the styles (`defs`, empty = every one in content); the biomes farms are built in are the styles' weighted biomes; each farm picks its style (`FarmSite.def`) with a roll drawn after the layout seeds (so the seeds did not move).
- `FarmLayout.build(def, layout_seed)` (`src/world/farm_layout.gd`): the yard in the farm's own frame (origin on the terrace top at the middle, front −z facing the castle).
  - A fence ring (`fence` segments, pieces ≤ 6 m, 1.3 m high) on the terrace edge with the gate opening in the front middle; `lane` (the gate + 0.5 m each side) stays clear to the middle.
  - Packing on a 1 m grid, each piece as near a yard corner or edge as it fits (either way round), 1.5 m inside the fence and 2 m from the others: barn (a back corner, a seeded mirror picks which), house (the other back corner), pens biggest first (front corners, then the sides, then the back), the well beside the lane. Pulling to corners matters: pulling towards points part-way in left only slivers between pieces and the dairy's third pen did not fit.
  - A pen (`FarmPen`, `src/world/farm_pen.gd`): its rect (heads × area a head, at least 4 m each way), `pen_fence` pieces round it and one `pen_gate` piece (2 m) in the side facing the yard's middle, `gate`, animal `spots` (1.5 m grid, 0.8 m in).
  - Buildings and the well are one box each (`house`, `barn`, `well` segments; roofs come with the meshes in task 3); `house_door`/`barn_door` are just outside the middle of the side facing the yard's middle. Open `spots` for people on a 3 m grid, 1.2 m clear of anything and outside pens.
  - Segments are `CastleSegment`s (kind, boxes, bounds, `index` = the key for health in saves and sync, health from `FarmDef.health_of`), so Phase 27 can break them as castle walls are broken.
  - `unplaced` lists any piece that did not fit (tests require none).
- **Field plots** (`FarmPlot`, `src/world/farm_plot.gd`; `FarmSites.plots_of(farm)`, laid on first ask and kept on the site): a grid of the style's `plot_size` centred on the yard, in the farm's frame; rings from the first whose cells clear the terrace by `PLOT_GAP` 1 m (for 8 m plots on a 32 m yard: 4 m off it) out to 3 rings. A plot is skipped in front of the gate (the column at x = 0, local −z: the way to the castle), within 10 m of the castle, nearer another farm than this one, over a cave mouth, under 1 m over the sea, or rising more than `plot_size × tan(max_field_slope)` (8 m at 15°: 2.1 m) over a 3 × 3 sample. Nearest ring first, flattest first within it, up to `plots`. A plot keeps `index`, `local`, `centre` (world, y the mean ground), `size`, `rise`, `ring`.
  - Seed 1: all 274 plots wanted found for 28 farms (~4 ms a farm, once).
- Tests: `tests/unit/test_farm_layout.gd` (every style × 24 seeds: all fits, inside the yard, pieces apart and off the lane, lane and gate open, the fence closed elsewhere, doors clear, pens closed but for one gate on the inner side with room for their heads, spots; mirror varies; style checks and pick), `test_farm_sites` (every farm has a style by its biome and a layout; plots gentle, dry, off the yard, the lane and the castle, nearer their own farm).

### Task 3: meshes, collision, flora (2026-11-19)

- `FarmMeshes` (`src/world/farm_meshes.gd`, plain class): one flat-shaded, vertex-coloured mesh per farm in its own frame, ~2800 triangles, 2–4 ms to build.
  - The terrace: the whole yard from its top (y 0) down to 1 m below `ground_low`, the style's `stone_color`, an earth top (`soil_color` lightened).
  - The gate ramp: from the front gate (local −z) down to the lowest ground, 0.6 m down a metre out, 2–12 m long (`FarmSite.ramp_size`, `on_ramp`), 0.3 m wider than the gate each side, sunk into higher ground.
  - Fences (yard, pens): posts every ≤ 2 m and two rails; a pen gate is lighter wood with three rails and posts only at its ends. Only a look: the collision is the fence's whole box, so animals cannot slip between rails.
  - House: plastered walls (`wall_color`), timber corner posts and a beam round the wall tops, a door on the yard side. Barn: wooden walls, a 3 × 3.2 m door on the yard side. Both under a gabled roof (ridge along the longer side, rise 0.45 × the shorter side, 0.4 m eaves) with gable ends and an underside.
  - Well: a stone ring with dark water, two posts, a beam and a small gabled roof.
  - Field plots: a 4 × 4 grid draped on `TerrainShape` heights 8 cm over the ground, furrows along local x in two soil tones (ploughed for now; crop stages come in Phase 26). Plots do not follow dug terrain yet.
  - Public helpers on `CastleMeshes` (`box`, `quad`, `tri_out`) so both builders share the winding rule.
- Collision (`collision_boxes`: terrace + every segment box; `collision_hulls`: the ramp and the two roofs) on one `StaticBody3D` on the terrain layer: dragons land on roofs and in the yard.
- `FarmView` (`src/world/farm_view.gd`) and `FarmLayer` (`src/world/farm_layer.gd`, `World.farm_layer`, every machine), as the castle ones: 4 times a second, farms within 400 m of a terrain viewer that needs collisions are made solid; within 1200 m × the view distance option of the camera (at most the terrain's view distance) they are drawn; freed 150 m past either; `ensure(id)` pins one for 5 s (for `tpfarm`, task 4). A server never draws and lays no plots for it. Perf section `farms`.
- Flora: `FloraScatter.scatter(..., castles, farms)` also skips plants on a farm's yard (+ 2 m for the terrace wall), its gate ramp (+ 2 m) and its plots (+ 0.5 m). `FloraScatter.farms_for(sites, cell)` → `FarmSites.touching(rect, reach())` lays the plots on the main thread (`FarmSites.reach()`: the farthest a yard or plot corner can lie from a farm's middle, for the biggest style). The flora layer, the server's `FloraFinder`s (plants to eat, trees, givers) and `World.flora_in_cell_at` all pass the world's farms, so plant indexes agree everywhere (harvest state is not saved, so the shift in old worlds is harmless, as with castles).
- Seen with the renderer (seed 1): farm, dairy and grain yards sit on their terraces with the ramp down the front, the plots lie as furrowed fields round them, faces all point out (a first build had no vertex-colour material and was all white).
- Not yet: creatures do not stand on the terrace (animals and humans walk through it) — Phase 25 needs farm-aware ground, as `CastleGround`. Digging under a plot leaves it floating.
- Test: `tests/unit/test_farm_meshes.gd` (terrace into the ground, collision, ramp, mesh size and plots on the ground, roof faces out, no plants on a yard, ramp or plot, the layer makes, draws, frees and pins farms, a server never draws).

### Task 4: console, scenario, wiki (2026-11-19)

- `FarmCommands` (`src/world/farm_commands.gd`, registered by `Main` beside the castle commands): `farms [radius]` (6 km by default; id, style, biome, distance, compass way, "[in scene]"), `tpfarm [id|nearest] [yard|barn|house|field|gate|above]` (`place_of`: the yard spot nearest the gate, the middle of the barn's or house's ridge, the first plot, 3 m past the foot of the gate ramp on the ground, 40 m over the middle; `FarmLayer.ensure` first), `farm info [id]`. `CastleCommands.compass` is now public (both lists use it).
- Scenario `farm` (seed 1): the nearest farm is `-1_0/0` (a `farm`, forest, 150 m from the fort `-1_0`, terrace 2.8 m on its low side, 10 plots). The dragon lands on the terrace (12.91 m, top 12.9), on the barn's ridge (21.0 m; eaves 17.4) and on a field (on the ground); no plants on the yard, ramp or plots (245 round it); drawn only with a renderer; freed 9 km away. With the renderer: three screenshots (`out/farm_view*.png`).
- `Scenario.wants_farms()` was not needed: farms have no live state yet (no creatures, no saves), so older scenarios are unchanged. It comes with farm animals (Phase 25).
- Wiki: `docs/wiki/farms.md` (with a `farms` table from `content/farms` by `tools/wiki.sh`), a Farms column in the castles table, links from the README, `castles.md`, `world.md` and `console.md`.

## As built — Phase 24

### Task 1: `RoadNet` (2026-11-20)

- `src/world/road_net.gd` (rules) and `src/world/road_edge.gd` (one road). `World.road_net()` makes it on first use over `World.farm_sites()`.
- **Which castles are joined:** the plan said each castle to its two nearest within 4 km. That rule is not symmetric (B may be among A's two nearest while A is not among B's), so a castle's roads would hang on castles up to 8 km off. Built instead: castles A and B, at most `MAX_CASTLE_ROAD` 4 km apart, are joined when no third castle is nearer to both of them than they are to each other (`joined`: the relative neighbourhood graph). It is symmetric, joins every castle to its nearest neighbour, never runs a road past a castle that stands between, and needs only the castles within 4 km of one end. Seed 1 (no nests or lairs checked), 7 × 7 cells: 2.5 castle roads a castle, every castle has one.
- **Farm roads:** each castle to each of its farms (`road_of_farm`).
- **A road** (`RoadEdge`): `id` "<a>|<b>" with the two site ids in string order (`id_of`; a farm id holds a "/", a castle id never), `kind` `castle` or `farm`, `a`/`b`, and their points `a_point`/`b_point`: 3 m (`GATE_CLEAR`) past the foot of the gate ramp, straight out of the gate, on the ground (`castle_gate` from `CastleGround.ramp_frame`, `farm_gate` from `FarmSite.ramp_size`). `span()`, `end_at(site, other)`, `has_end`. The same object is given from either end (cached by id).
- **Queries:** `roads_of(castle)` (its farms' roads, then its castle roads nearest first), `neighbours(castle)`, `by_id`, `near(from, radius)` (by the straight line between the ends, nearest first; task 3 replaces it with the routed way), `distance_to(road, point)`.
- ~8 ms a castle the first time (castle cells within 4 km and their farms), then cached.
- Test: `tests/unit/test_road_net.gd` (ids from either end, symmetric and shared, the neighbour rule checked against every pair, the nearest is always joined, a road per farm, ends past the gates on the ground, `near`, the same seed the same roads).

### Task 2: `RoadRoute` (2026-11-20)

- `src/world/road_route.gd` (rules; reads only the terrain shape and the sites it is given, so it runs on a worker). `RoadRoute.for_road(shape, farm_sites, a, b)` gathers the castles, farms and plots near the road on the calling thread; `route(a, b)` gives the points on the ground, ≤ 6 m apart, or none.
- **Two passes.** A* on 32 m cells (`COARSE`; water deeper than 0.5 m and steps steeper than 0.6 closed, sites ignored) finds whether there is a way within `COST_CAP` 4 × the span and a corridor `CORRIDOR` 2 coarse cells each side; A* on 8 m cells keeps to it. The fine pass checks each step's midpoint as well as its ends (heights cached on a half-cell grid), so a bank or a shore between two cell centres is not missed. Cost per metre 1 + 10 × slope²; field plots × 4; castle and farm yards closed with a 4 m margin, none within 12 m of the road's own ends (the yards themselves stay closed). Search box: the ends' box grown by 35 % of the span (≥ 160 m). Weighted A* (`GREED` 2.5): about half the cells of 1.6 for roads a few % longer.
- **Shaping:** straightened (from each point the longest shortcut ≤ 96 m that costs ≤ 1.05 × the way it replaces, sampled every 4 m; a closed sample is never a shortcut), two Chaikin corner cuts (a cut over closed ground keeps the corner), laid on the ground every 6 m.
- **Cache and worker (`RoadNet`):** `route_of(edge)` routes now (or waits for a worker already on it); `request_route(edge)` starts a `WorkerThreadPool` task; `poll()` takes finished ones onto their `RoadEdge` (`points`, `routed`, `has_way()`, `length()`, `route_ms`, `route_cells`); `wait_all()` (World's `_exit_tree`). The same points from a worker as on the main thread.
- **Cost (seed 1, 5 × 5 castle cells, 35 roads):** 30 ms a road on average, farm roads 1–5 ms, long castle roads up to ~150 ms; way 1.09 × the straight line. Over the planned 20 ms for long castle roads, but each is routed once, on a worker. 9 castle roads have no way: all cross sea up to 70 m deep (no bridges).
- Test: `tests/unit/test_road_route.gd` (every farm road has a way and only deep water stops a castle road; gate to gate on the ground, ≤ 6 m apart, never shorter than the straight line; no deep water, no yard or castle, no step steeper than 1.5 × the limit; goes round a castle put in the way; no way out to sea; the same points from a worker).

### Task 3: ribbon meshes, flora, dug ground (2026-11-21)

- `RoadMeshes` (`src/world/road_meshes.gd`, plain class): a road's drawn line (`RoadEdge.drawn_line()`: from the foot of one gate ramp (`a_foot`) over its routed points to the other's (`b_foot`)) resampled every 2 m (`samples`); pieces of 48 steps (96 m; `piece_count`, `piece_range`, `piece_bounds`). Each step is three quads: the road (`RoadEdge.width()`: castle 3.4 m gravel, farm 2.6 m earth, a little shade by place) 8 cm over `TerrainShape` heights at its edges, and a 0.5 m verge each side, darker, its outer edge 12 cm under the ground so the ribbon's edge never floats. Flat-shaded, vertex colours, no collision. ~0.7 ms a piece.
- **Dug ground:** a step whose ground (middle or either edge) is within a dug sphere grown by 0.3 m is left out; a piece all dug away is not drawn.
- `RoadView` (`src/world/road_view.gd`): one routed road's pieces in the scene; `update` frees those past range + slack and lists the missing ones; `on_edit` rebuilds the built pieces a dig may reach.
- `RoadLayer` (`src/world/road_layer.gd`, `World.road_layer`, machines that draw only): every 0.25 s asks `RoadNet.candidates` for the roads within 800 m × the view distance option (at most the terrain's) of the camera (again once it moved 64 m), has the unrouted ones routed on workers (`World` calls `RoadNet.poll` each frame), and builds missing pieces nearest first, one a frame; freed 100 m past range. `on_edit` from `TerrainEdits.applied`. Perf section `roads`.
- `RoadNet.candidates(rect)`: every road whose search box (`RoadRoute.search_box`, where its route must lie) meets `rect`, routed or not; cached per 256 m tile (castle roads of castles within √2 × 4 km + 2 pads; farm roads only of castles within 1 km, so far castles' farms are not worked out). `castle_roads_of(castle)` (no farms). `near` now goes by `candidates` and the routed way (`distance_to` uses the points once routed; `distance_to_line`).
- **Flora skips roads:** `FloraScatter.scatter(..., roads)` keeps a plant within the road's half width + verge + 0.5 m of its drawn line in its place with scale 0 (see `DECISIONS.md`: indexes must not hang on which roads a machine has routed). `roads_for(net, cell, route_now)` gives the routed roads near a cell (asks workers for the rest, or routes them now for `World.flora_in_cell_at`); `routes_ready` says whether all are routed. The flora layer holds a cell until they are (`_held`, rechecked every 8 frames; `is_settled` waits for them); `FloraFinder` (server and client: plants to eat, trees, givers) skips scale-0 plants and does not cache a cell scattered before its roads were routed. Seed 1, the fort's first farm road: 11 of 158 plants in its 3 cells kept off it.
- Seen with the renderer (`tools/screenshot.sh farm`): an earth track from the farm's gate through the forest to the fort, trees cleared off it.
- Test: `tests/unit/test_road_meshes.gd` (even samples, ramp foot to ramp foot, on the ground facing up, pieces cover the road, dug steps left out, `candidates` finds every road through a rect, no plant on a road and the same indexes as without roads, the finder skips them, the layer builds in range and frees past it, rebuilds on a dig, one budget a check).

### Task 4: `RoadFollow`, console, scenario, wiki (2026-11-21)

- `RoadFollow` (`src/humans/road_follow.gd`, plain rules): `line_from(edge, site)` (the drawn line from that end), `start(c, edge, site, run)` / `stop` / `is_on_trip`, `nearest`, `point_along`, `left_along`, `steer` (aims `LOOK_AHEAD` 4 m along the line past the nearest point; over `JOIN` 6 m off, straight onto the line first; arrived within 2 m of the end), `speed` (`HumanDef.road_speed` 1.2 × walk or run while on the road: within its half width + 0.5 m; a rider walks × 1.2 or canters), `think`. Creature fields `road`, `road_id`, `road_at`, `road_run`, `road_half` (server only, not sent or saved).
- `HumanBrain.think`: after flight, raids, crews, a dragon in sight and an alarm, a human on a road follows it (out of its castle's gate first by `route`); at the end the end becomes its home and it patrols there. On a road it sees dragons round where it is (`sees`), not round its far home.
- Nobody is sent along roads by the game yet: Phase 27 sends sally parties and farmers. The human player gets no road speed (backlog; movement is client-predicted).
- `RoadCommands` (`src/world/road_commands.gd`, registered by `Main`): `roads [radius]`, `tproad [id|nearest] [a|b|middle|<0..1>]` (`place_of`), `road info [id]` (`measure`: steepest rise over 4 m, lowest ground over the sea), `road walk <role> [run] [id]` (server: a human at the end nearer you, sent to the other).
- Scenario `road` (seed 1): the fort `-1_0`'s farm road (117 m routed) and the nearest castle road with a way (`-1_1|-2_2`, 2.6 km; the fort's own three cross the sea); steepest 32 % / 53 % over 4 m, lowest 11 m / −0.47 m (a ford, under the 0.5 m `WADE`); no plants on either; the dragon stands on the road (`tproad`); a footman runs the farm road (123 m in 18 s, at most 1 m off the line) and stops at the farm's gate; a walker goes 1.68 m/s (1.4 × 1.2). With the renderer: drawn, three screenshots (`out/road_*.png`).
- Test: `tests/unit/test_road_follow.gd` (line from either end, nearest and along, joining from off the road, walks × road_speed and stops at the end with its home there, runs, sees round where it walks, fights then walks on, a footman walks seed 1's farm road over the terrain).
- Wiki: `farms.md` ("Roads": fords, people keep to roads; console table), `console.md`.


## Phase 25 — farm animals (plan, 2026-11-21)

Umbrella decision 5 in detail. Four tasks, as in the ROADMAP.

### Task 1: bodies and content

- **New fauna** (`content/fauna/`, no `habitats`: never wild-spawned; they live only in pens):

  | id | body | m (l × h) | kg | meat → food | health | walk / run | feature |
  |---|---|---|---|---|---|---|---|
  | `cow` | quadruped | 2.0 × 1.4 | 90 | 110 → `beef` | 70 | 1.0 / 6 | `udder` (udder, short horns, patches) |
  | `pig` | quadruped | 1.3 × 0.8 | 70 | 80 → `pork` | 50 | 1.0 / 6.5 | `snout` (snout disc, flop ears, curly tail) |
  | `sheep` | quadruped | 1.2 × 0.95 | 45 | 40 → `mutton` | 35 | 1.0 / 7 | `wool` (fleece over the body, dark face) |
  | `chicken` | `bird` | 0.4 × 0.45 | 2 | 6 → `chicken_meat` | 6 | 0.6 / 4.5 | `comb` (comb, wattle, beak, tail) |

  The goat pen uses the wild `goat` as it is (a tame goat is a goat in a pen).
- **Masses are game scale, not real:** an adult dragon carries 120 kg (earth 180), so a small farm cow (90 kg; scale 0.9–1.1: 66–120 kg; first planned at 110 kg, lowered in task 4 so every adult can lift any cow) can be carried off, as the play-test asks. A horse (350 kg) still cannot.
- **Bird body** (`FaunaDef.BIRD`): a round body, neck, head, two legs (the view's leg swing works for two hips: they alternate) and two folded wings as their own meshes, which the view flaps while it runs (a chicken flutters; it does not fly). Chickens are `prey` (they zigzag).
- **Meat foods** (`content/foods/`): `beef`, `pork`, `mutton`, `chicken_meat` (food 40–45 a portion as other meats; the corpse's meat / food is its portions). Moved here from task 3: content needs them to load.
- XP: the mass rule as every animal (a cow ~ the boar's). No factor for livestock.

### Task 2: pens

- **`FarmHerds`** (`src/world/farm_herds.gd`, plain, as `CastleGarrison`): one per farm, made on first look: kind → full head count (`FarmDef.pens`) and heads left; `died(kind)`, `count`, `differs`, `to_save` / `from_save` (saved in task 4). No regrowth (Phase 28).
- **`FarmGround`** (`src/world/farm_ground.gd`, plain, as `CastleGround`): creatures stand on the terrace top in the yard, on the top of a fence, building or well box where one stands (so a fence is a 1.3 m step an animal cannot climb), and on the gate ramp. `WorldCreatureTerrain` asks it after the castles. Humans now stand on farms too (Phase 23 left them walking through the terrace). `FarmSite.broken` (segment index → true; empty until Phase 27 breaks things) is skipped, as a castle's rubble.
- **`FarmAnimalService`** (`src/world/farm_animal_service.gd`, plain over the `FaunaSim`, run by `FaunaService` beside the garrisons): a farm within `ENTER` 600 m of a player gets its pens' animals spawned on the pen spots (seeded yaw and scale), one group per pen; folded back into the counts past `LEAVE` 900 m; `CAP` 80 live farm animals on the server, nearest farms first. New `Creature` fields `farm` (farm id) and `pen` (index in the layout's pens); server only, not sent or saved (the saved thing is the count).
- **`PenBrain`** (`src/life/pen_brain.gd`, plain; `CreatureBrain` sends a creature with `farm` set there): idle, it grazes or walks to another spot of its pen; frightened (a dragon or predator it sees within its flee distance, a hit, or a pen-mate's alarm: pen animals share their pen's alarm as a herd does) it runs to the pen spot farthest from the danger and stands facing away; chickens zigzag about the pen while the danger is near. A pen has no inner walls, so the run is straight.
- **Strays go wild:** a pen animal that is not held and stands outside its pen (rect + 1 m) — dropped there by a dragon, washed out by a water jet, or out through a broken fence — leaves the farm for good: one fewer in its pen; it becomes a wild animal of the fauna cell it stands in (removed when that cell is not active), as a stable's horse whose rider died.
- **Broken fence → wild:** when any fence or gate segment of a pen is in `FarmSite.broken`, its live animals go wild at once and bolt away from the pen's middle (scared), and those not live are struck off. Phase 27 breaks fences; for now the console's `farm fence break <pen>` marks a pen's gate broken on the server only (no mesh change, not saved or sent: Phase 27 does those).
- A pen animal killed is struck off its pen at once (the corpse is meat as a wild animal's).
- **Console** (`FarmCommands`): `farm animals [id]` (pen by pen: kind, left/full, live), `farm fence break <pen> [id]`.

### Task 3: produce

- **`FaunaDef` "Produce" group:** `produce` (a good id: `milk`, `eggs`, `wool`; empty = none), `produce_hours` (in-game hours for one unit from one head), `produce_by` (`farmer`: milked or sheared, waits on the animal; `self`: an egg laid in the coop), `produce_max` (units a head holds or a coop keeps per hen before none are added). Goods become `GoodDef`s in Phase 27; until then the id is only checked to be set when `produce_hours` is.

  | kind | produce | every | by | max a head |
  |---|---|---|---|---|
  | cow | milk | 12 h | farmer | 1 |
  | goat | milk | 24 h | farmer | 1 |
  | sheep | wool | 96 h | farmer | 1 |
  | chicken | eggs | 24 h | self | 2 |
  | pig | — | | | |

- **`ProduceRules`** (`src/world/produce_rules.gd`, plain static): a pen's stock is worked out from the clock, never ticked: a record `{stock, at}` (units, in-game time it held) gives `stock_at(record, heads, def, now)` = min(stock + heads × elapsed hours / `produce_hours`, heads × `produce_max`). A farm never touched has stock 0 at time 0, i.e. full. `take(record, n, now)` (farmers in Phase 26, the console now) brings it forward and takes up to n. Heads lost only lower the cap.
- Console `farm produce [id]` (stock by pen), `farm take <pen> [n]`.

### Task 4: saves, sync, scenario, wiki

- **`farms.json`** (`WorldSave` kind, format 1, in `SaveMigrations.STEPS`): only farms that differ from the seed: `{"<farm id>": {"pens": {kind: left}, "produce": {kind: [stock, at]}}}`; a missing file = every farm untouched. Applied to each farm on first look (as castles).
- **Farm state record** (`EntitySync`, as the castle record; `PROTOCOL_VERSION` + 1): pen counts and produce stock of farms within 1.5 km of a client, sent on change; clients' `farm animals` / `farm produce` read it. The animals themselves go through the fauna roster.
- **Scenario `farm_animals`** (seed 1, the fort's farm `-1_0/0`): pens spawned with the style's heads, all inside their pens on the terrace; a dragon landing in the yard makes the chickens and pigs run to the far side of their pens; an adult grabs a cow and flies off with it, drops it outside: it is struck off and goes wild; kill a pig: meat, XP, struck off; fly 2 km away and back: the counts hold, the dead stay dead; the produce stock grows with `time` and `farm take` takes it.
- **mp test:** a bot near a farm sees its animals; the record reaches it.
- **Wiki:** `farms.md` ("Farm animals": what each farm keeps, carrying them off, console), `food-and-hunting.md` (the new meats), `console.md`.

## As built — Phase 25

### Task 1: bodies and content (2026-11-21)

- `content/fauna/cow.tres`, `pig.tres`, `sheep.tres`, `chicken.tres` as planned (sheep are a `herd`); foods `beef` (45 a portion), `pork`, `mutton` (40), `chicken_meat` (15); cries `cry_moo` (new), `cry_grunt` (pig), `cry_bleat` (sheep), `cry_cluck` (new).
- `CreatureMeshBuilder`: features `udder` (`_cow`: three dark patches, udder, side ears, short pale horns, dark nose), `snout` (`_pig`: snout disc with nostrils, forward-flopped ears, curled tail), `wool` (`_sheep`: fleece over body and neck, dark face, muzzle, ears and legs, a woolly poll); body `bird` (`_bird`: body, pale breast, neck, head, beak, comb, wattle, tail feathers, two thin legs, two wing meshes at `wing_at`). `CreatureView` hinges the wings (`_wings`) and flaps them while it runs, flees or is held.
- Registry: a farm's pen kinds must be fauna that graze or are prey; a fauna without habitats must be in some farm's pens. Wiki fauna table: "Lives in" lists "farm pens (styles)".
- Scenario `farm_animals` (part 1, the look): the row standing side on; screenshots `row`, `chickens`, `cow`.
- Test: `test_fauna` (`test_farm_animals_have_bodies_and_meats`; the habitats rule).

### Task 2: pens (2026-11-21)

- `FarmHerds` (`src/world/farm_herds.gd`): `full`/`left` per kind from `FarmDef.pens`; `count`, `total`, `died`, `empty`, `fill`, `differs`, `to_save` (`{"pens": {kind: left}}`), `from_save` (unknown kinds dropped, capped at full).
- `FarmGround` (`src/world/farm_ground.gd`): `site_at` (a 64 m index of the farms worked out, rebuilt when `FarmSites.version` moves; `FarmSites.known()`), `stand` (yard: terrace top + the grid's height; ramp; else the ground), `refresh`. `FarmSite.broken` / `broken_version` / `set_broken`. `WorldCreatureTerrain` asks it where no castle is: humans now stand on farms too.
- `PenBrain` (`src/life/pen_brain.gd`): `think`, `pen_of`, `world_spot`, `danger` (hit, a threat in flee range, else the pen's alarm), `far_spots`; idle grazes 60 % of spells (4–12 s) or walks to a random pen spot; shy runs to the farthest spot (prey: one of the 4 farthest, again every ~1.2 s) at ≤ 1.5 × the distance m/s and stands facing away. `Creature.farm` / `pen`; `CreatureSenses.farm`; `FaunaSim.farms` (id → site; `FarmAnimalService.find`, cached); `CreatureBrain` sends a farm animal to `PenBrain` after the castle's tame ones.
- `FarmAnimalService` (`src/world/farm_animal_service.gd`, `FaunaService.farm_animals`, updated once a second after the garrisons; perf section `farm_animals`): `ENTER` 600 / `LEAVE` 900 m, `CAP` 80, nearest farms first; spawns each pen's heads on its spots (one group a pen, seeded scale, yaw and a 0.3 m jitter); `died` strikes one off; `fold` (a held one goes wild instead); `check_pens` each update: strays (out by `OUT` 1 m, not held) and the animals of a pen with any broken fence or gate piece go wild (`_go_wild`: struck off, a new group, its spawner cell, removed if that cell is not active; a broken pen's also run from its middle for 6 s and its unspawned heads are struck off).
- Console (`FarmCommands`, now given the session): `farm animals [id]`, `farm fence break <pen> [id]` (server only; the gate is not drawn broken, saved or sent until Phase 27).
- Scenario `farm_animals` part 2 (`wants_farms`): the fort's farm `-1_0/0` (3 cows, 4 pigs, 10 chickens) fills 60 m off the gate, each in its own pen on the terrace; landing by the cow pen sends the 3 cows to its far side; chickens by the coop head for ≥ 3 spots; the pig pen's gate broken, the 4 pigs run off wild. Screenshots `pens`, `cows_shy`.
- Test: `tests/unit/test_farm_animals.gd` (herds, ground with a broken gate, a fence stops a running cow, graze in the pen and run to its far side, chickens scatter, fold / kill / stray, a broken pen, nearest first).

### Task 3: produce (2026-11-21)

- `FaunaDef` "Produce" group (`produce`, `produce_hours`, `produce_by` `BY_FARMER`/`BY_SELF`, `produce_max`); content as planned (cow milk 12 h, goat milk 24 h, sheep wool 96 h, all 1 a head by a farmer; hens eggs 24 h, 2 a hen, laid). Registry: `produce` and `produce_hours` together; `produce_max` > 0; `produce_by` known.
- `ProduceRules` (`src/world/produce_rules.gd`): `hours_of(clock)` (in-game hours since the world began), `gives`, `cap`, `stock_at`, `take` (whole units; returns the new record and how many).
- `FarmHerds.produce` (kind → [stock, at]), `stock(kind, now)`, `take(kind, n, now)`; `differs` once any is taken; saved as `"produce": {kind: [stock, at]}`.
- Console: `farm produce [id]`, `farm take <pen> [n] [id]` (server).
- Scenario `farm_animals` part 3: the fort farm's 3 cows milked dry, 1.5 milkings back 6 in-game hours later.
- Tests: `test_farm_animals` (`test_produce_grows_from_the_clock_and_is_taken`, `test_herds_keep_produce_in_their_save`).

### Task 4: saves, sync, scenario, wiki (2026-11-21)

- Cow mass 110 → 90 kg: at 110 a third of the cows (scale over 1.03) were too heavy for an adult (120 kg).
- `farms.json`: `WorldSave.farms`, written and read beside `castles.json`, `SaveMigrations.STEPS["farms"]` (format 1); `FarmAnimalService.to_save` / `from_save` (kept until the farm is looked at); `Session` loads and saves it.
- Sync: `FarmHerds.version`; `EntitySync._sync_farms` / `farm_record` / `farm_sync` / `farms` (client); `PROTOCOL_VERSION` 27. The animals themselves go through the fauna roster as any creature.
- Scenario `farm_animals` part 4: an adult by the cow pen grabs a cow ("bit cow, holding it"), flies off with it, carries its beef carcass; the cow is struck off; 2 km away the farm's animals fold away; back, as many as were left (the run-off pigs stay gone). Scenario `save_reload` checks a farm's lost animal through a save and a load in a second process.
- mp test: a farm near BotA loses an animal and is milked; BotA is told both (the bot is not near enough for the animals themselves).
- Tests: `test_world_save` (farms round trip; no farms.json), `test_farm_animals` (only changed farms saved; loaded before a look).
- Wiki: `farms.md` ("Farm animals", console rows), `food-and-hunting.md` (generated), `console.md`.

## Phase 26 — crops and farmers (plan, 2026-11-21)

Umbrella decisions 6 and 7 in detail. Four tasks, as in the ROADMAP. An in-game hour is 50 real seconds (a 20-minute day).

### Task 1: `CropDef` and `FieldRules`

- **`CropDef`** (`src/world/crop_def.gd`, content kind `crops`, `content/crops/*.tres`): `id`, `display_name`, `stage_hours` (three numbers: sown → sprouting, sprouting → growing, growing → ripe), `water_stages` (which of sown, sprouting, growing need watering before they grow), `spoil_hours` (ripe this long unharvested → spoilt), `yield_good` and `yield_amount` (a good id and units a ripe plot gives a farmer; goods become `GoodDef`s in Phase 27, until then only checked to be set), `food` (a `FoodDef` id) and `portions` (a ripe plot's food for a dragon; a growing plot gives half), look (`shape`: `grain`, `leafy`, `root`; colours and heights by stage).

  | crop | hours (sown / sprouting / growing) | water | yield | food (food / water a portion) | portions |
  |---|---|---|---|---|---|
  | `wheat` | 8 / 16 / 24 (2 days) | sown, growing | 4 wheat | `wheat` 6 / 1 | 8 |
  | `barley` | 6 / 14 / 22 | sown, growing | 4 barley | `barley` 6 / 1 | 8 |
  | `cabbage` | 6 / 18 / 30 | all three | 6 cabbage | `cabbage` 8 / 6 | 8 |
  | `carrot` | 6 / 14 / 26 | sown, growing | 5 carrots | `carrot` 9 / 3 | 6 |
  | `turnip` | 6 / 12 / 20 | sown | 5 turnips | `turnip` 10 / 3 | 6 |

  New foods `wheat`, `barley`, `cabbage`, `carrot`, `turnip` (content kinds have their own ids, so crop, food and later good may share one). Dragons get no ability energy from them (only `energy_foods` give it).
- **Stages** (`FieldRules`): `stubble` (empty: harvested, eaten, spoilt; needs ploughing) → `ploughed` → `sown` → `sprouting` → `growing` → `ripe`. Refines decision 6: harvest, a dragon's meal and spoiling leave stubble, not a ploughed plot, so every cycle has all four of the farmer's jobs (plough, sow, water, harvest).
- **`PlotState`** (`src/world/plot_state.gd`, plain): `crop` (id; empty while stubble or ploughed), `stage`, `at` (in-game hour the stage began, or the plot was last watered: a stage that needs water times its growth from the watering), `watered`, `eaten` (portions a dragon has taken), `cycle` (sowings so far; seeds the next crop). `to_save` / `from_save` as a short array.
- **`FieldRules`** (`src/world/field_rules.gd`, plain static):
  - `seeded(farm, plot)`: the starting state from the farm's layout seed and the plot's index: a stage and how far into it (so a new world's fields are mixed: stubble, green, ripe), the crop from `FarmDef.crop_weights`.
  - `crop_for(farm, plot, cycle)`: the crop sown, a weighted pick from a hash of the farm, plot and cycle.
  - `job_of(state, now)`: the job a plot wants (`plough`, `sow`, `water`, `harvest`, or none) — what `FarmerBrain` reads.
  - `grow(state, now)`: the clock's part: a stage whose time is up (and that was watered if it needed it) moves on; a ripe plot past `spoil_hours` spoils. Several stages at once when much time passed.
  - `work(state, job, now, farm, plot)`: a farmer's job done (returns the harvest: good and amount).
  - `advance(state, now, farm, plot, farmers)`: the off-screen work-out: grow, and while the plot waits on a job and the farm has farmers, the job is done `JOB_HOURS[job]` × max(1, plots / (farmers × `PLOTS_A_FARMER` 4)) hours after it fell due, moved to the next 6:00 when that is at night (farmers work 6:00–20:00). Event by event, at most `MAX_STEPS`; past 30 days only the last 30 are worked out. Returns the harvests. With no farmers, plots stop at the next job (ripe ones spoil to stubble and stay).
- **`FarmWork`** (`src/world/farm_work.gd`, plain, one per farm, made on first look; beside `FarmHerds`): the plots' states (seeded), `farmers_full` / `farmers_left` (`FarmDef.farmers`), `barn` (good → units harvested; the store Phase 27 builds on), `touched` (a farmer, a dragon or the console changed a plot: only then is the farm saved — an untouched farm is worked out again from the seed and the clock on every machine), `version`. `advance(now, live)`: every plot grown; with `live` false the farmers' work is worked out too.
- Test `tests/unit/test_field_rules.gd`: the cycle stage by stage, no growth without water, spoil, harvest yield, seeded mix, the off-screen work-out (a farm with farmers keeps its fields going over days; one without stops; night pushes work to the morning; a long gap is bounded), the same answer worked out in one go or in many small steps.

### Task 2: saves, sync, drawn plants

- **Saves:** `farms.json` format 2 (`SaveMigrations.STEPS["farms"]`: format 1 → 2 changes nothing; the new keys are optional): a touched farm's record gains `"plots": [[crop, stage, at, watered, eaten, cycle], ...]`, `"farmers": n` and `"barn": {good: n}`. `FarmAnimalService` and the new `FarmWorkService` each write their keys into the same farm record.
- **`FarmWorkService`** (`src/world/farm_work_service.gd`, server, run by `FaunaService` beside the farm animals once a second): `work_of(site)`, and `update(viewers)`: the farms within the sync range (1.5 km) of a player are advanced to now (live: grow only, while their farmers are spawned; else the work-out); a plot whose stage changed bumps the version. Farms further away are not touched until looked at.
- **Sync:** the farm state record (`EntitySync`) carries `FarmWork`'s record as well (plots, farmers, barn), sent on change; the version is herds + work. A client with no record for a farm works its plots out from the seed and its clock as the server does (`FieldRules.advance` on the seeded states), so far fields look right before the record comes.
- **Drawn plants:** `FieldMeshes` (plain): one small flat-shaded clump mesh per crop shape and stage (stubble: short pale stalks; sown: dark soil marks; sprouting: tiny shoots; growing / ripe: the crop's own shape and colours, ripe taller and golden or full-headed). `FieldView` (on each drawn `FarmView`): one `MultiMeshInstance3D` per crop and stage the farm has, instances on a grid over each plot (grain 7 × 7, leafy and roots 5 × 5) draped on the terrain shape, seeded jitter; a partly eaten plot has fewer. Rebuilt only when the farm's plot key (crop, stage, eaten of each plot) changes, checked 4 times a second by `FarmLayer`. The ploughed furrows of the farm mesh stay under every stage.
- Tests: `test_world_save` (plots round trip; a format 1 file loads), `test_farm_work` (only touched farms saved; the client work-out matches the server), `test_field_meshes` (a mesh per crop and stage, instances on the ground, fewer when eaten, rebuilt only on change).

### Task 3: farmers

- **`content/humans/farmer.tres`:** `role` `farmer`, weapon `pitchfork` (new: a long shaft with three tines; held as a spear, a weak thrust, 3 damage), helmet `straw` (new: a wide straw hat), a smock (no mail), health 30, armour 0, sight 60 m, morale 0.1 (flees from any dragon it cannot fight: from a juvenile up; a hatchling it pokes at), walk 1.3 m/s, run 5 m/s. Not part of any garrison.
- **`FarmWorkService` spawns farmers** as `FarmAnimalService` does pens: a farm within `ENTER` 600 m of a player has `farmers_left` farmers spawned at the house door by day (6:00–20:00); folded back past `LEAVE` 900 m or when they go indoors at night; `CAP` 24 live farmers. `Creature.farm` set; a farmer killed is struck off (`farmers_left` − 1; no regrowth until Phase 28). While a farm has live farmers its plots only grow by the clock; the jobs are theirs.
- **`FarmPaths`** (`src/world/farm_paths.gd`, plain): ways in the yard over the layout's open `spots` (neighbours 3 m apart are clear of everything, so a straight walk between them is never blocked) to the gate, the doors, the well and the pen gates, then down the ramp and out to a plot. Worked out per farm once (breadth-first over ~60 spots).
- **`FarmerBrain`** (`src/humans/farmer_brain.gd`, plain; `CreatureBrain` sends a human with `farm` set here): a dragon seen → flee (towards the house, then away) unless it fights a hatchling as `HumanBrain` does; else its job: `pick` (urgent first: harvest a ripe plot, water a dry one; then milk, shear, gather eggs where a pen's stock is ≥ 1; then plough, then sow; the nearest free one, reserved so two farmers never take the same plot or pen), walk there (water: by the well first), work `WORK_SECONDS` (plough 8, sow 6, water 5, harvest 8, milk / shear / eggs 6) in the new `Creature.State.WORK` (synced as any state: the view bends it over and swings its arms, the tool down), then carry the harvest or produce to the barn door (added to `barn`). Nothing to do: it stands about the yard. At 20:00 it walks into the house (folded; at 6:00 out again).
- Tests: `test_farmer` (job choice and order, reservations, paths reach every door, gate and plot on 24 seeds, a farmer works a plot through a whole cycle with time sped up, milks the cows into the barn, flees a dragon, goes in at night).

### Task 4: eating crops, console, scenario, perf, wiki

- **A dragon eats a plot:** `Session._feed` (after food items, before wild plants): a plot of a farm whose ground is under the mouth (within its square and 2.5 m over the ground) that is growing or ripe is food: `CropDef.food`, `portions` (half while growing) less `eaten`; eating adds to `eaten` (touched); all eaten → stubble. `last_feed` `crop:<id>`. Humans playing eat it too, as they eat plants.
- **Console** (`FarmCommands`): `fields [id]` (plot by plot: crop, stage, hours left, water, job, reserved by), `field <plot> <stage> [crop] [id]` (server: set a plot), `field grow <hours> [id]` (server: work the farm out that much further: its plots' times moved back), `farmers [id]` (left/full, live, each one's job), `barn [id]`.
- **Scenario `crops`** (seed 1, the fort's farm `-1_0/0`): farmers spawn at the house by day; a stubble plot set by the console is ploughed, sown, watered and (with `time` sped) harvested by the farmers, the yield in the barn; at night they go in; a dragon eats a ripe wheat plot (food up, the plot stubble); fly 2 km away, `time` forward a day, back: the fields moved on and the record matches. Screenshots `fields`, `farmer_work`.
- **Perf:** `perf_server` gets a farm in range of one of its bots (farmers, pens and fields live); the server budget must hold.
- **mp test:** a bot near a farm sees a plot change stage (the record).
- **Wiki:** `farms.md` ("Crops and farmers", the crops table from `content/crops` by `tools/wiki.sh`, eating fields, console), `food-and-hunting.md` (the crop foods, generated), `console.md`.

## As built — Phase 26

### Task 1: `CropDef` and `FieldRules` (2026-11-21)

- As planned: `CropDef` (`src/world/crop_def.gd`, kind `crops`; `hours_of`, `needs_water`, `total_hours`, `problems`), five crops and their foods (`content/crops`, `content/foods`), `PlotState`, `FieldRules` (`job_of`, `grow_step`/`grow`, `work`, `portions`/`eat`, `work_hour`, `slowness`, `advance`, `seeded`, `pick_crop`), `FarmWork` (`of`, `picker`, `advance(now, live)`, `work`, `eat`, `set_plot`, `add_to_barn`, `farmer_died`, `look_key`, `to_save`/`from_save`).
- Registry: crop problems, a crop's food must exist, a farm's `crop_weights` must name crops. Wiki: the foods table names the field a crop food comes from.
- Off-screen: one wheat cycle is ~53 working hours (jobs 4.5 h, growth 48 h) plus the nights it waits; the test asks for at least 3 harvests in 10 days.
- Test: `tests/unit/test_field_rules.gd`.

### Task 2: saves, sync, drawn plants (2026-11-21)

- `FarmWorkService` (`src/world/farm_work_service.gd`, `FaunaService.farm_work`, updated once a second after the pens; perf section `farm_work`): `work_of`, `update(viewers, now)` (farms within `RANGE` 1.5 km), `add_to_save(out)` (merges `plots`, `farmers`, `barn` into the pens' records), `from_save` (records with any of those keys; kept until looked at). `is_live` is false until task 3.
- Off-screen harvests go to the barn without touching the farm (`add_to_barn(..., touch = false)`): the seed and the clock give them again, so an untouched farm still saves nothing.
- `farms.json` format 2 (`SaveMigrations._farms_1_to_2`, no change). `Session` loads and saves both services' keys.
- Sync: `EntitySync.farm_record(id, herds, work)` (either may be null; version = herds + work); `_sync_farms` goes over both services' farms. `PROTOCOL_VERSION` 28.
- Drawing: `FieldMeshes` (`clump(crop, stage)`, cached; `spots(site, plot, crop, eaten_share, shape)`: 7 × 7 grain, 5 × 5 others, seeded jitter, turn and size, fewer when eaten), `FieldView` (child of a drawn `FarmView`; `show_states` rebuilds only when `FarmWork.key_of` of some plot changed; one `MultiMeshInstance3D` per crop and stage, no shadows). `FarmLayer.fields` (a Callable) feeds drawn farms 4 times a second; `Session.farm_fields(site)`: the server's `FarmWork`, or a client's from the last record, or worked out from the seed and the clock before one comes.
- Seen with the renderer (`tools/screenshot.sh crops`): ripe wheat golden with ears, sprouts, sown soil marks, stubble.
- Tests: `test_farm_work.gd` (service, save merge, record, the client's one-go work-out equals the server's hourly one, clumps, spots on the ground and thinning, rebuild only on change, the layer draws what it is given), `test_world_save` (plots round trip, format 1 loads). Scenario `crops` part 1.

### Task 3: farmers (2026-11-21)

- `content/humans/farmer.tres` as planned (role `farmer`, `pitchfork`, `straw` hat; health 30, morale 0.1, sight 60 m, walk 1.3 / run 5 m/s). New `HumanDef.WEAPONS` `pitchfork` (drawn: shaft, crossbar, three tines; thrust as a spear) and `HELMETS` `straw` (wide brim, low crown).
- `Creature.State.WORK` ("work", synced as any state): `BipedPose.work(t)` bends the body forward (−0.45), feet apart, both arms driving the tool down and back, one stroke a 1.1 s.
- `FarmPaths` (`src/world/farm_paths.gd`): yard nodes = the layout's open spots + the lane + named places (`gate_in`, `house`, `barn`, `well`, `pen<i>`: 1 m before a door or pen gate, beside the well), joined within 4.5 m where a straight walk keeps 0.4 m off every box and pen; Dijkstra then shortcut. Outside: `gate_out`, the ramp's `foot`, four corners 5 m out from the terrace; walks there keep off the terrace's square + 1.5 m. Tested on every style × 24 seeds: every place reached from the gate, barn, house and well with no blocked leg.
- `FarmerBrain` (`src/humans/farmer_brain.gd`) as planned, plus:
  - **Hiding:** a farmer in or within 12 m of the yard runs (along its way) into the house from a dragon it will not fight, and is folded there; the farm's `FarmWork.hide_until` (now + 0.6 h) keeps its farmers in. Out on the fields it runs away instead. What it carried is dropped at the barn.
  - **Walks:** a point is skipped when the farmer is blocked while facing it (not while still turning); blocked short of the end by 3 m or more the walk fails and the job is dropped (no work done on the wrong spot).
  - Claims in `FarmWork.claims` ("plot<i>", "pen<i>" → creature id). Tending takes up to 6 units from a pen (`FarmHerds.take`), carried to the barn as milk, wool or eggs.
- **Off-screen work never runs behind the farmers' backs:** `FieldRules.advance(..., not_before)` and `FarmWork.live_at` (the last hour its farmers were out): a job left undone when the farmers went in (night, a dragon, players gone) is done off-screen from that hour on, not back-dated. Found by the cycle test: at nightfall a whole day's left-over jobs were done in one update.
- `FarmWorkService` farmers: `ENTER` 600 / `LEAVE` 900 m, `CAP` 24, spawned at the house door by day (not while hiding), one group a farm; `INDOORS` farmers folded each update; a held farmer is struck off when its farm folds; `died` strikes one off (`FarmWork.farmer_died`). `FaunaSim.farm_works` / `farm_herds` / `farm_paths` / `hours` give the brain its farm (`CreatureSenses.farm_work`, `farm_herds`, `farm_paths`, `hours`). `Scenario.wants_farms()` switches farmers too.
- Tests: `tests/unit/test_farmer.gd` (paths, jobs claimed by urgency, a plot through a whole cycle by live farmers in one day — plough, sow, water, harvest, all four jobs worked —, milking into the barn, hiding and coming out again, running off over the fields, poking a hatchling, in at night and out in the morning, a death struck off, folding), `test_field_rules` (not before). Scenario `crops` part 2 (farmers out by day, one harvests on the plot itself; screenshot `farmer_work`).
- Wiki tables: the humans table lists the farmer "on a farm".

### Task 4: eating crops, console, scenario, perf, wiki (2026-11-21)

- **Eating a field:** `Session._feed_on_field` (after food items, before wild plants): `FarmWorkService.plot_at(mouth, ground)` (the plot whose square holds the mouth, at most 2.5 m over the ground) with portions left (`FieldRules.portions`: ripe all, growing half) is eaten through `FeedRules` like any food (`last_feed` `crop:<id>`); `FarmWork.eat` touches the farm; eaten bare it is stubble.
- **Fields worked out before the farmers come back:** `FarmWorkService.update` advances the fields before it spawns farmers, so a farm whose farmers come out after a long absence gets the gap worked out first (found by the scenario: a day away changed nothing).
- Console (`FarmCommands`): `fields [id]`, `field <plot> <stage> [crop] [id]`, `field grow <hours> [id]` (every plot's times and `live_at` moved back, then worked out), `farmers [id]`, `barn [id]`; clients read the record (`Session.farm_fields`).
- Scenario `crops` part 3 (seed 1, `-1_0/0`): `fields` lists the plots; `field` sets a ripe wheat plot, the dragon lands on it and eats it to stubble (food +47.9 of 48); 2 km away the farmers fold; a day on, back: the fields moved on and the save record holds them; at nightfall the farmers go in, none lost.
- **Perf:** `perf_server`'s first bot circles 300 m from the farm nearest its spot (`0_-1/0`): 7 farmers and 34 pen animals live; server 127 ms/s (119 without the farm in range; budget 150); `farm_work` 0.3 ms/s.
- mp test: plot 0 of BotA's farm set ripe wheat reaches BotA in the record.
- Wiki: `farms.md` ("Crops and farmers" with the `crops` table, eating fields, console rows), `console.md`, `food-and-hunting.md` (crop foods, task 1), `humans.md` (the farmer row, task 3).
- Test: `test_farmer` (`test_the_time_away_is_worked_out_before_the_farmers_come_back`).

## Phase 27 — farm store and broken farms (plan, 2026-11-22)

Umbrella decisions 8 (the store) and 3 (building health) in detail. Four tasks, as in the ROADMAP. `FarmWork.barn` (Phase 26's tally) becomes the `FarmStore`.

### Task 1: `GoodDef`

- **`GoodDef`** (`src/world/good_def.gd`, content kind `goods`, `content/goods/*.tres`): `id`, `display_name`, `color`, `weight` (kg a unit; what a farmer carries in Phase 28), `food` (a `FoodDef` id, empty when a dragon cannot eat it) and `portions` (food portions one unit gives). `value()`: food × portions (how filling a unit is; the store is eaten most filling first). `problems()`.
- **Goods:** `milk` (a pail), `eggs` (a basket), `wool` (no food), `wheat`, `barley`, `cabbage`, `carrot`, `turnip` (a sack: the crop's food, portions = the crop's plot portions / its yield, so a harvest feeds a dragon as much as the field did), `beef`, `pork`, `mutton`, `chicken_meat` (a side of meat: the meat food, 1 portion; no farm makes them yet, the store and the console can hold them).
- **New foods** `milk` (food 4, water 10 a portion) and `eggs` (food 8, water 1).
- **Registry:** good problems; a good's food must exist; a crop's `yield_good` and a fauna's `produce` must be goods.
- **Wiki:** a goods table in `farms.md` from `content/goods` (`tools/wiki.sh`); the foods table names the goods a food comes in.
- Test: `test_goods` (every good checked, crop and produce goods exist, `value`, the registry catches a bad one).

### Task 2: `FarmStore`

- **`FarmStore`** (`src/world/farm_store.gd`, plain): good id → units (a float: a dragon eats a unit a bite at a time), `capacity` (whole units, `FarmDef.store_capacity`: farm 120, dairy 100, grain 160). `add(good, n)` → units taken in (a full store turns the rest away: lost), `take(good, n)`, `units(good)`, `total()`, `space()`, `edible()` (goods with food, most filling first), `bite(portions)` → [good, portions eaten] off the most filling edible good, `to_save` / `from_save` (`{good: units}`, unknown goods dropped, capped).
- **`FarmWork.store`** replaces `barn`: harvests, milk, wool and eggs go in through `FarmWork.store_add` (live farmers at the barn door, the off-screen work-out — untouched, as before — and the console). A full store wastes the harvest (the plot still goes to stubble).
- **Saves:** `farms.json` format 3 (`SaveMigrations._farms_2_to_3`: a record's `barn` becomes `store`). **Sync:** the record's key is `store`; `PROTOCOL_VERSION` 29.
- **Console** (`FarmCommands`): `store [id]` (each good: units, food in it; total / capacity), `store add <good> <n> [id]`, `store take <good> <n> [id]` (server); `barn` stays as another name for `store`.
- Tests: `test_farm_store` (add to capacity, take, bite order and fractions, wool never bitten, save round trip and bad entries), `test_world_save` (format 2 → 3), the farm and farmer tests on `store`.

### Task 3: buildings with health

- **`AbilityDef.wood_ratio`** beside `stone_ratio`: fire 2.0, frost 0.8, water 1.0, rock spit 1.5, catapult stone 1.5, arrow and bolt 0. Frost and water raised from the umbrella's 0.6 / 0.4 so a barn (400) washes away in ~65 s of water jet and freezes in ~40 s; fire burns it in 10 s.
- **Every elemental attack hurts every building (checked):** the registry refuses a dragon's or a siege engine's ability that does damage with a `stone_ratio` or `wood_ratio` of 0 (human shots, arrows and bolts, may be 0).
- **Health:** `CastleWalls` is reused per farm (segment index → damage; `broken_in(segments)` added for a farm's layout). `FarmStrike` (`src/world/farm_strike.gd`, plain static, the farm's frame): `claw_segments`, `cone_segments`, `splash_segments`, `solid_at` as `CastleStrike`'s for a `FarmSite` (its `closest` reused).
- **`FarmBuildingService`** (`src/world/farm_building_service.gd`, server, `Session.farm_buildings`): `hit`, `claw` (`FarmDef.claw_ratio`), `breath` (× `wood_ratio`), `shot` (splash × `wood_ratio`), `stops_shot` (a shot flying into a standing building), `set_damage` (a save, or the server's word on a client), `break_now`, `add_to_save` / `from_save` (`"walls": {index: damage}` in the farm's record). Called beside `CastleWallService` from `AbilityService` (breath, shot) and `CombatService` (claw). A break sets `FarmSite.broken`, cues `rock_crash`, rebuilds the farm's view.
- **Broken looks and solids:** `FarmMeshes.build` / `collision_boxes` / `collision_hulls` leave broken segments out (no roof either); a broken building or fence is a low heap of charred timber (`CastleMeshes.rubble_boxes` in dark wood) drawn but not solid, so a dragon can walk into a broken barn. `FarmView.set_broken` rebuilds body and mesh; `FarmGround` already stands creatures by `broken`.
- **What breaking does:** a broken pen fence or gate lets its animals out (Phase 25's `check_pens`); a broken house hides nobody (its farmers run off over the fields instead); a broken barn is open to a dragon (task 4).
- **Saves and sync:** the farm record (`farms.json` and `EntitySync.farm_record`) carries `walls`; the record's version adds the walls' version; a client sets the damage and rebuilds the view. `PROTOCOL_VERSION` 30.
- **Console:** `farm walls [id]` (damaged and broken segments), `farm hit <segment|kind> <damage> [id]`, `farm break <segment|kind> [id]` (server; `farm fence break` now goes through it and is saved and sent).
- Tests: `test_farm_buildings` (strike tests, ratios, a fire breath burns the barn in about 10 s and a water jet washes a fence, broken segments not solid, a broken pen lets the animals out, save and record round trip, the registry rule).

### Task 4: raiding the store, scenario, wiki

- **A dragon eats the store:** `Session._feed_on_store` (after food items, before fields): the mouth over a broken barn's ground (within its bounds + 1 m, at most 3 m over the yard) or, for a dragon small enough for the door (legs + body under 2 m: a hatchling or juvenile, not an adult at 2.7 m), within 1.5 m of its door. Each tick takes `FeedRules.portions_per_tick_for` off the most filling edible good (`FarmStore.bite`) through `FeedRules` like any food; `last_feed` `store:<good>`; the farm is touched. Wool and an empty store give nothing (`store:empty`). Only dragons raid (a human player's buying comes with the economy).
- **Scenario `farm_store`** (seed 1, the fort's farm `-1_0/0`): the console fills the store (eggs, milk, wool); an adult fire dragon burns the barn down (broken, no longer solid, in the save record), lands in it and eats until eggs and milk are gone and wool is left; a pen fence washed out by a water dragon (console species) lets its animals out. Screenshots `barn_burnt`, `store_raid`.
- **mp test:** a broken barn and a store change reach BotA in the record.
- **Wiki:** `farms.md` ("The farm store", "Breaking a farm", goods table, console rows), `abilities.md` (wood ratio), `console.md`.

## As built — Phase 27

### Task 1: `GoodDef` (2026-11-22)

- As planned: `GoodDef` (`src/world/good_def.gd`, kind `goods`: `is_food`, `value`, `problems`), twelve goods (`content/goods`), foods `milk` and `eggs`. Unit portions: wheat and barley 2, cabbage 1.33, carrots and turnips 1.2, milk 3, eggs 2, meats 1.
- Registry: good problems, a good's food, crops' `yield_good` and fauna `produce` must be goods. Fixture `content_fixture/goods/sour_milk.tres`.
- Wiki: goods table (`<!-- table:goods -->`, "The farm store" in `farms.md`); the foods table lists "a farm's store" as a source. `ADDING_CONTENT.md`: "Farm good".
- Test: `tests/unit/test_goods.gd`.

### Task 2: `FarmStore` (2026-11-22)

- As planned: `FarmStore` (`src/world/farm_store.gd`: `add`, `take`, `units`, `total`, `space`, `edible`, `bite`, `food_value`, `to_save`/`from_save`, `describe`), `FarmDef.store_capacity` (farm 120, dairy 100, grain 160; a `FarmWork` made without a style holds 120).
- `FarmWork.store` replaces `barn`: `store_add` (returns the units taken in; `touch` false for the off-screen work-out), `store_take`, `store_bite`. Live farmers, the off-screen harvests and the console go through it.
- `farms.json` format 3 (`SaveMigrations._farms_2_to_3`: `barn` → `store`); the record's key is `store`; `PROTOCOL_VERSION` 29.
- Console: `store [id]` (and `barn`), `store add|take <good> <units> [id]`.
- mp test: 3 eggs put in BotA's farm's store reach BotA in the record.
- Tests: `tests/unit/test_farm_store.gd`; `test_world_save` (store round trip, format 2 → 3); `test_farmer`, `test_farm_work`, `test_field_rules` on the store.

### Task 3: buildings with health (2026-11-22)

- As planned: `AbilityDef.wood_ratio` (fire 2, frost 0.8, water 1, rock spit and catapult stone 1.5) and `does_damage()`; the registry refuses a dragon's or siege engine's damaging ability with a 0 stone or wood ratio (fixture `damp_breath`).
- `CastleWalls.broken_in(segments)`; `FarmStrike` (`src/world/farm_strike.gd`; `solid_at` counts the terrace too, so a shot stops on it); `FarmBuildingService` (`src/world/farm_building_service.gd`, `Session.farm_buildings`, made on every machine): `hit`, `claw`, `breath`, `shot`, `stops_shot`, `set_damage` (clients and loads; mends too), `break_now`, `version_of`, `add_to_save`/`from_save`, `extra` (test farms). A break cues `rock_crash`, rebuilds the view (`FarmView.set_broken`) and, on the server, runs `FarmAnimalService.check_pens`.
- Hooks: `AbilityService` (breath pass, shot splash, `stops_shot` in flight; stat `wood_hits`), `CombatService` claw (result ", wood n").
- Looks: `FarmMeshes.build` draws a broken segment as `CastleMeshes.rubble_boxes` in charred wood (stones for the well); `collision_boxes` / `collision_hulls` leave broken segments and their roofs out.
- A fire breath from 4 m before the barn also breaks the yard fence pieces beside it (the cone reaches them).
- `FarmerBrain._flee`: with the house broken a farmer runs off instead of hiding.
- Record and saves: `EntitySync.farm_record(id, herds, work, walls)` (`walls` key; version adds the walls'); `_sync_farms` also sends farms that were only hit; a client's `farm_sync` sets the damage. `farms.json` records gain `walls` (format 3 already allows it). No protocol bump past 29 (task 2's bump in the same phase covers the record's new key).
- Console: `farm walls [id]`, `farm hit <segment|kind> <damage> [id]`, `farm break <segment|kind> [id]`; `farm fence break` goes through the service (saved, sent, drawn).
- mp test: BotA's farm's barn broken reaches BotA.
- Tests: `tests/unit/test_farm_buildings.gd` (fire ~10 s on the barn, frost ~42 s, water washes a fence, shots, arrows do nothing, broken not solid and no roof, a gate opens its pen, save and record round trip, client mend, the registry rule), `test_farmer` (broken house: run off).
- Wiki: `farms.md` "Breaking a farm", console rows; `castles.md` links to it.

### Task 4: raiding the store, scenario, wiki (2026-11-22)

- `StoreRaid` (`src/world/store_raid.gd`, plain): `at_store(site, mouth, def)` (a broken barn's ground + 1 m, the mouth at most 3 m over the yard; a standing barn only within 1.5 m of its door and only for a dragon that `fits_door`: legs + body under 2 m, so hatchlings and juveniles, not adolescents or adults — the plan's `dragon_radius` test let an adult in), `REACH` for the farm lookup.
- `Session._feed_on_store` (after food items, before fields; dragons only): `FarmWork.store_bite` off the most filling edible good through `FeedRules`; `last_feed` `store:<good>` or `store:empty`.
- Heaps drawn in wood darkened 0.4 (0.55 read as black holes with the renderer).
- Scenario `farm_store` (seed 1, fort farm `-1_0/0`, adult fire dragon): `store add` fills eggs 2, milk 2, wool 5; an adult at the standing barn's door gets nothing; fire burns the barn in 10 s (not solid, the view rebuilt, in the save record); in the ruins it eats eggs then milk (food +~56), the wool stays, `store:empty`; a water jet washes a pen's gate away in 10 s and its animals are gone. Screenshots `barn_burnt`, `store_raid`.
- Tests: `test_farm_store` (`test_where_a_dragon_gets_at_the_store`).
- Wiki: `farms.md` (raiding the store, "Coming next").

## Phase 28 — defending farms, travel and regrowth (plan, 2026-11-22)

Umbrella decision 9 in detail, on top of Phase 27's store and broken buildings. Four tasks, as in the ROADMAP. Raid parties (`GarrisonService.send_raid`, `HumanBrain._raid`) and roads (`RoadFollow`) are reused; farmers' hiding (`FarmWork.hide_until`, folded indoors) is reused for farmers who reach the castle.

### Task 1: the farm alarm and the sally

- **The alarm:** a farmer or pen animal of a farm that runs from a dragon (`Creature.State.FLEE` with a dragon sensed) raises the farm's alarm: a `farm_alarm` event from `FaunaSim` ({farm, dragon, position}), at most one per farm every `SallyRules.ALARM_EVERY` (5 s).
- **Farmers flee by road:** a farmer in or near the yard still runs into the standing house; one out on the fields, or with the house broken, runs to its castle along the farm's road (job `ROAD`, `RoadFollow` on the farm → castle line, at a run). At the castle's end it is folded as indoors (`INDOORS`) and the farm's `hide_until` keeps its farmers in; they come out at the house door later as hiding ones do. A farm without a road (no way over the land) runs away over the fields as before. The road line reaches the brain through `CreatureSenses.farm_road` (`FaunaSim.farm_road`, the farm end first; routed once on the server).
- **The sally:** `SallyRules` (`src/humans/sally_rules.gd`, plain static): `size(garrison, def)` = min(`CastleDef.sally_max`, `RaidRules.spare`) (fort 4, castle 6; a home guard stays), `turn_home(size, dead, calm, out)`: half dead, no dragon within `AREA` (150 m) of the farm for `CALM` (20 s), or out longer than `MAX_SECONDS` (300 s). `SallyService` (`src/humans/sally_service.gd`, server, run by `FaunaService` once a second): a farm alarm makes the farm's castle (held, not empty) send one sally per farm at a time through `GarrisonService.send_raid` (live humans free to go first, the rest spawned at the gate; riders on stable horses). **Sally party ids are negative** (raid parties are positive), `raid_nest` 0, `raid_to` the foot of the farm's ramp.
- **By road:** each member starts on the castle → farm road (`RoadFollow.start`, run); `HumanBrain._raid` marches along a road while it has one (`RoadFollow.march`), straight on from its end. A sally member sees dragons as a garrison human does (not only raid targets), leashed round the farm (its `home` is the farm), and fights them on the way too. At the farm it stands within `SallyRules.AT_FARM` (10 m) of the ramp's foot. Turning home it gets the farm → castle road and marches into the courtyard (`home_from_raid`); with no player within `GarrisonService.LEAVE` of the farm or any member, the whole sally is home at once (`fold_raider`). No off-screen fight: only players are at farms.
- **Console:** `farm alarm [id]` (raise the alarm at the nearest farm, as if a farmer saw you), `farm sally [id]` (the farm's sally: members, where, why home).
- Tests: `test_sally` (rules; a farmer runs along the road and is folded at the castle; a sally member marches along the road, fights a dragon in sight, turns home; the service sends one sally per farm, ends it when calm, folds it when nobody is near).

### Task 2: farmers carry goods to the castle

- **The castle store:** `CastleDef.store_capacity` (fort 300, castle 500); a `FarmStore` per castle in `GarrisonService.stores` (made on first look, empty), saved in `castles.json` as `"store"`. Console `castle store [id]`. Not synced (only the server's console reads it until the economy).
- **`CarryRules`** (`src/world/carry_rules.gd`, plain static): loads leave at `LOAD_HOURS` (10:00 and 15:00) when the farm's store holds at least `MIN_UNITS` (10); a load is up to `LOAD_KG` (60 kg, by `GoodDef.weight`), the goods with most units first (`load(store) -> [[good, units], ...]`, taken out of the store).
- **Live:** at a load hour a free farmer takes job `CART` (claim `"cart"`): to the barn, takes the load, out of the gate and along the road to the castle at a walk; at the castle's end the load goes into the castle store (`FarmWork.ship`, a Callable `FarmWorkService` sets); it walks back along the road and takes up farm work again. Killed on the road, the load is lost; folded on the way there, it is delivered; at night on the road it walks on.
- **Off-screen:** `FarmWork.advance` (not live) takes a load at each load hour since `carried` (the hour of the last one, saved; never before `live_at`) and ships it. A load makes the farm touched (saved), so the castle store never gets a load twice after a restart.
- Tests: `test_carry` (load choice by weight, off-screen loads shipped once, saved hour, a live farmer carries a load down the road and back).

### Task 3: farms regrow the castle

- **Empty, not cleared:** `CastleGarrison.is_cleared()` means a ruin for good (`cleared`) only; `is_empty()`: it has humans in its style but none left, and is not cleared. `check_cleared(farms_held)`: cleared only when no human is left *and* no farm of it has a farmer. `GarrisonService.farms_held` (a Callable, set by `FaunaService` from `FarmWorkService`; tests without farms: none) gives it; a farmer's death checks its castle again (`GarrisonService.check_ruin`), so the last farmer of an empty castle's last farm makes it a ruin (clear XP to players near, as before). An empty castle does not raid or sally; its stable keeps its horses.
- **Recruits:** `CastleGarrison.levy` (progress, saved `"levy"`): while a held castle is short (`next_levy()`), each of its farms with ≥ 2 farmers adds one recruit an in-game day. A recruit's role is the next short one, but riders and knights only once the castle has a group (`GROUP`, 4) again. Off-screen (no player within `ENTER` of the castle or the farm) the recruit is counted at once. Near a player it walks: spawned at the farm's ramp foot, on the farm → castle road; reaching the castle's end it joins the garrison (counted, a courtyard spot as home); killed on the way, nothing is gained; folded on the way, it is counted.
- **Farmers and herds regrow:** `FarmWork.regrow` (progress, saved `"regrow"`): one farmer a day per farm with ≥ 2 left, up to full; `FarmHerds.regrow` (per kind, saved `"regrow"`): one head a day per pen kind with ≥ 2 left. `FarmWorkService.regrow(days)` / `FarmAnimalService.regrow(days)` beside `GarrisonService.regrow` (farms looked at or saved).
- **Old worlds:** a castle cleared under Phase 20's rule had its soldiers all dead; its farms are now empty by rule (`FarmWork` of a cleared castle's farm has no farmers), so old worlds stay as they were. `castles.json` format 4 (`_castles_3_to_4`): a cleared castle's record gets `"farms_emptied": true`; the server strikes those farms' farmers off once on load (saved in `farms.json`, so a later rule change cannot bring them back) and drops the flag.
- Messages: "Every soldier of the fort is dead. Its farms will send new ones." (empty); "… is a ruin for good" (cleared, XP).
- Tests: `test_castle_garrison` (empty vs cleared, levy order and the group rule), `test_garrison` (recruit walks in, dies, folds), `test_farm_work` / `test_farm_herds` (regrowth), `test_world_save` (castles 3 → 4).

### Task 4: console, scenarios, mp, balance, wiki

- Console: `farm regrow <days> [id]` (pass days of regrowth for the castle and its farms), `castle levy [id]`.
- Scenario `farm_defence` (seed 1, fort farm `-1_0/0`): a dragon lands on the fields; a farmer runs; the alarm brings a sally down the road (screenshot `sally_road`); the dragon flies off; the sally turns home and is back in the courtyard; a farmer flees by road when the house is broken.
- Scenario `castle_refill`: kill the fort's garrison (console), the castle is empty (not cleared, message); days pass with a player near: recruits walk in from the farm (screenshot `recruit_road`); empty every farm and kill the rest: a ruin for good with XP.
- mp test: the sally and a recruit are seen by BotA (fauna roster), the castle record holds the refilled count.
- Balance: sally size against an adult; recruits a day against castle size (a fort back in ~3 days with 2 farms).
- Wiki: `farms.md` ("Defending farms", "Carts to the castle", "Farms regrow the castle"), `castles.md` (cleared vs empty), `console.md`.

## As built — Phase 28

### Task 1: the farm alarm and the sally (2026-11-22)

- As planned: `SallyRules` (`src/humans/sally_rules.gd`: `size`, `turn_home`, `near_farm`, `is_sally`; `ALARM_EVERY` 5 s, `ALARM_REACH` 80 m, `AT_FARM` 10 m, `AREA` 150 m, `CALM` 20 s, `MAX_SECONDS` 300 s), `CastleDef.sally_max` (fort 4, castle 6), `SallyService` (`src/humans/sally_service.gd`, `FaunaService.sallies`; `alarm`, `update`, `turn_home`, `sally_of`, `describe`; `road_of` for tests).
- The alarm: `FaunaSim._farm_alarm` (a `farm_alarm` event; `FaunaSim.time` counts stepped seconds); `FaunaService` sends it to `SallyService.alarm`.
- **The calm clock starts once the first member is at the farm** (`at_farm`); found by the test: a dragon that flew off at once turned the sally home halfway down the road.
- Roads: `RoadFollow.march(c, castle, pace)` (on along the road, × `road_speed` on it; false at its end) and `start_line` (a line without a `RoadEdge`); `HumanBrain._raid` marches a party's road first. `FaunaSim.farm_road` / `CreatureSenses.farm_road` (`FaunaService.farm_road`: routed once per farm, cached). `home_from_raid` takes a member off its road.
- Farmers: job `ROAD` (`FarmerBrain._run_road`): round the terrace to the ramp's foot by `FarmPaths` first (found by the test: straight from behind the yard it ran into the terrace), then the road at a run; at its end `INDOORS` and `hide_until`.
- Sensing: only raids on nests (`raid > 0`) take on only their targets.
- Console: `farm alarm [id]`, `farm sally [id]`.
- Tests: `tests/unit/test_sally.gd` (rules; a farmer on the fields runs to the castle by road; the alarm sends a sally of 4 down the road, one per farm, all at the farm, home once calm and back in the courtyard; a sally fights a dragon at the farm; nobody near folds it; an empty castle sends nobody).
- Wiki: `farms.md` "Defending farms", console rows.

### Task 2: farmers carry goods to the castle (2026-11-22)

- As planned: `CarryRules` (`src/world/carry_rules.gd`: `hours_between`, `due`, `enough`, `load`, `units_of`, `kg_of`; `LOAD_HOURS` 10:00 and 15:00, `MIN_UNITS` 10, `LOAD_KG` 60; plus `SLACK` 3 h: a live farmer still takes a load up to 3 h after its hour, and `MAX_BACK` 240 h: off-screen loads are worked out at most 10 days back). Whole units only (a load is carried, not bitten).
- Castle store: `CastleDef.store_capacity` (fort 300, castle 500); `GarrisonService.stores`, `store_of(id)`, `store_add(id, load)`; saved as the castle record's `"store"` (a record may hold only a store). An optional key: no castles.json format bump (task 3's format 4 comes anyway). Not synced.
- `FarmWork.carried` (the hour of the last load; saved `"carried"` in farms.json, optional key, no bump), `ship` (Callable; `FarmWorkService.castle_store`, set by `FaunaService` to `GarrisonService.store_add`), `send_load(hour)`, `take_load()`, `cart_wanted` (console). **The first look sets `carried` to now** (no loads from before it: an untouched farm's past is not worked out twice). Off-screen `advance` grows the fields to each load hour after `max(carried, live_at)` and ships the load then, so a load takes what the store held at its hour; a farm with no farmers left sends none.
- Live: job `CART` (`FarmerBrain._pick_cart` before field jobs; claim `"cart"`; `job_index` `CART_BARN` → `CART_OUT` → `CART_BACK`): to the barn by `FarmPaths`, takes the load (`carried` = now), to the ramp's foot and along the farm's road (`RoadFollow.march`, a walk × `road_speed`), delivers at the road's end (`FarmerBrain.deliver`), walks the reversed line back and takes up farm work at the ramp's foot.
- Dragons: seen before it is out of the farm, the load goes back into the store and it flees as any farmer (`_drop_cart`); on the road out it runs on (`road_run`) and delivers; on the way back it runs to the castle by road (job `ROAD` from the nearest point of the line). Killed: the load is lost; folded (`FarmWorkService._fold_one`): delivered.
- Console: `castle store [id]`, `farm cart [id]` (live: the next free farmer takes a load; else shipped at once); `farm info` shows the last load's hour.
- Tests: `tests/unit/test_carry.gd` (load hours and due, a load by weight, off-screen loads shipped once and the saved hour after a restart, none while live nor without a castle, the castle store's save, a live farmer down the road and back, folded delivered / killed lost, a dragon before it leaves puts the load back).
- Wiki: `farms.md` "Carts to the castle", console rows.

### Task 3: farms regrow the castle (2026-11-22)

- `CastleGarrison`: `is_cleared()` = the `cleared` flag only; `is_empty()`, `is_held()`, `state_name()`; `check_cleared(farms_held)`; `levy` (saved `"levy"`), `next_levy(pending)` (footmen, archers, then mounted roles once `GROUP` 4 are there counting recruits on the way; never catapults or horses), `levy_due(days, farms, pending)`, `join(role)` (a mounted man brings a horse to a short stable).
- `GarrisonService`: `farms` (Callable: castle site -> {farm id: farmers left}; `FarmWorkService.farmers_of`), `farm_road` (Callable: `FaunaService.farm_road`), `farms_held`, `levy_farms` (farms with `FarmWork.KEEP` 2 farmers, by id), `check_ruins` (each update: an empty castle whose farms have no farmer is cleared, XP as before), `take_emptied` (told once until held again), `_levy` in `regrow` (after the group regrowth; farms take turns), `send_recruit` (near a player within `ENTER` of the castle or the farm's road end: spawned at the farm's end of the road, `raid` = `RECRUIT`, `raid_home`, on the road at a walk; else counted at once), `_update_recruits` (in the courtyard: joins `_live` with a courtyard home; nobody within `LEAVE`: counted and removed), `died` (a recruit: nothing gained). `strike_off` and `died` go through `_check_ruin`.
- `FarmWork.KEEP` 2, `FarmWork.regrow_farmers(days)` (saved `"farmer_regrow"`), `FarmHerds.regrow_heads(days)` (saved `"pen_regrow"`); `FarmWorkService.regrow`, `farmers_of`, `empty_farms_of`; `FarmAnimalService.regrow`. `FaunaService` runs the three regrowths each second and `tell_castles` (cleared: XP and "no soldier or farmer is left"; emptied: "Every soldier of the fort is dead. Its farms will send new ones.").
- Old worlds: castles.json format 4 (`SaveMigrations._castles_3_to_4`: cleared, or every human role at 0, gets `"cleared"` and `"farms_emptied"`); `GarrisonService.farms_to_empty`, `FaunaService.empty_old_farms` after loading (farmers struck off and saved; the flag is not saved again).
- `Session.human_spawn_point` skips empty castles too. Console: `castle clear` kills the farms' farmers first (a ruin, as before); `garrison` / `castle kill` show held / empty / cleared.
- Tests: `tests/unit/test_levy.gd` (empty vs cleared, levy order and the group rule, levy progress and save, farmers and pen heads regrow and save, the last farmer makes a ruin, no farms clears at once, recruits counted away, a recruit walks the road in and joins, killed / folded recruits, castles 3 -> 4).

### Task 4: console, scenarios, mp, balance, wiki (2026-11-22)

- Console: `farm regrow <days> [id]` (`FarmCommands.regrow`: the farm's castle's groups and levy through `GarrisonService.regrow_castle`, every farm of it: farmers and pen heads), `castle levy [id]` (`CastleCommands.levy_info`: held / empty / cleared, farms and their farmers, recruits walking, the next role and when).
- `GarrisonService.regrow_castle(site, days)` (one castle's `grow` + `_levy`; `regrow` uses the same `_regrow_one`).
- `FarmerBrain.ROAD_FOOT` (3 m): a farmer running for the road takes it near the ramp's foot (a sally standing there blocked the last waypoint).
- Scenario `farm_defence` (seed 1, `-1_0/0`): farmers out, the dragon lands on the fields, the alarm sends 4 down the road (screenshot `sally_road`), there in ~20 s, the dragon gone: home after 20 s calm, all back in the courtyard; the house broken: a farmer runs the road into the fort (~20 s).
- Scenario `castle_refill` (seed 1, fort `-1_0`, one farm): every soldier killed: empty, message, `castle levy`, no sally; a day of the clock: a recruit walks up the road (screenshot `recruit_road`, ~80 s) and joins with a courtyard home; `farm regrow 2` brings more; killed again and the farmers too: cleared, XP, message; a ruin gets nobody back.
- Scenarios place the dragon on the ground (`teleport_local`), not by `tp`: an adult dropped 30 m up glides ~140 m before landing.
- mp test (`_farm_defence`): BotA sees a sally and a recruit; the recruit put in the courtyard joins and BotA's castle record holds the refilled footmen.
- Balance: as planned (see `DECISIONS.md`); test `test_an_empty_fort_refills_in_days` (two farms 3–4 days, one 4.5–6).
- Wiki: `farms.md`, `castles.md` (refill time), `console.md`.

