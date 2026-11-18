# Castles, humans and horses (Phases 15–22, umbrella note)

Goal (owner request, 2026-11-16):
- Human castles in the world, with foot soldiers who attack on foot, archers who shoot arrows and catapults that throw stones at dragons.
- Knights, who are tough and dangerous.
- Horses, wild and tame; humans ride the tame ones.
- A castle near a player's nest raids it every few days with a group of humans, more of them the higher the player's level. The raids go on until every human at the castle is dead.
- A castle attacked but not cleared fills up again.
- Later, a player can play as a human with different weapons.

Owner choices (2026-11-16):
- Walls break into ruins.
- Raiders go for eggs and young, and also the mate and the player.
- Regrowth is slow: about one human a day per surviving group, knights last.
- "Play as a human" is a scheduled phase (22).

This note holds the shape of the whole feature and the decisions that span phases. Each phase adds its own note (`humans.md`, `siege.md`, `horses.md`, `raids.md`, `human_player.md`), or an "As built" section here, when it starts.

## Phases

| Phase | What | Note |
|---|---|---|
| 15 | Castles in the world: sites, layout, meshes, collision | this file |
| 16 | Humans on foot: body, brain, garrison, saves, sync | `humans.md` |
| 17 | Archers and catapults: non-dragon projectiles | `siege.md` |
| 18 | Horses: wild herds, tame horses, mounted humans | `horses.md` |
| 19 | Knights: armour, lance charge, shield | `humans.md` addendum |
| 20 | Breaking castles, cleared castles, regrowth | this file, addendum |
| 21 | Raids on the nest | `raids.md` |
| 22 | Play as a human (parts A–E, several sessions) | `human_player.md` |

Order matters:
- Horses come before knights, because knights ride.
- Garrison saving comes in 16, so killed humans stay dead from the start.
- Raids come after regrowth and clearing, because "raids stop when the castle is cleared" needs the cleared state.

## What is reused

- **Sites from the seed, never sent or saved.** The `Territories` (`src/ai/territories.gd`) and `NestSites` (`src/life/nest_sites.gd`) patterns: a hashed cell, a few tries for a flat spot, a cache, worked out on every machine.
- **Units = creatures.** Humans and horses run in the fauna stack: `Creature`, `FaunaSim`, `CreatureBrain`, `CreatureMotion`, `FaunaService` (reliable roster plus unreliable packed `CreatureState` at 10/s, `Interest` 300/350 m) and `CreatureView`.
  - A creature costs 2–4 µs per tick. An `NpcDragon` costs 25–45 µs and drags in a whole `Dragon` node, so humans are not NPC dragons.
- **Damage.** Humans hurt dragons with `CombatService.hurt_dragon(target, dmg, null)`, the wolf path (`bite_dragon` event). Dragons hurt humans with `FaunaService.damage(id, amount, killer)`.
- **Missiles.** `Projectile`, `AbilityService._fly`/`_impact` and the `projectile_fired` replay. `AbilityRules.lob_pitch` gives the aim.
  - `rock_spit.tres` is nearly a catapult stone.
  - The change needed is an owner that is not a dragon: `_fire`, `_shot_targets` and `_impact` read `session.dragons[owner_id]` today.
- **Time.** `WorldClock` deadlines in clock seconds, as in `WildDragonService.dead_until` and `MotherService.orphaned_until`.
- **Nests.** `NestService.nests` → `BuiltNest.position/owner/young/mate`. `spacing_refusal` is the template for "within X m".
- **State sync.** The `EntitySync` pattern: a per-peer `Interest` and an `{id: version}` map, sending only changed records.

## Decisions

1. **Castles are meshes, not voxels.**
   - A castle is a set of segments (wall runs, towers, gate, keep), each with health. They are built in code, flat-shaded, with box collision.
   - A broken segment swaps to a rubble mesh.
   - Voxel terrain can only remove material, has one surface material, and every edit is logged and saved forever; smooth walls would look like blobs.
2. **No change to the terrain generator.**
   - Sites are only already-flat spots (as with nests and lairs), and a stone plinth under the castle hides small bumps.
   - `GENERATOR_VERSION` stays 1. Flora skips castle footprints (a site check in `FloraScatter.scatter`).
3. **Sites.**
   - One chance per 2.5 km cell, hashed from the seed and the cell.
   - A site needs: plains, forest or coast biome; at least 4 m above sea; a flat spot (the `NestSites._is_good_ground` bump test over the footprint); at least 400 m from species nests and lairs.
   - Exact numbers are set in Phase 15.
4. **Data.**
   - `content/castles/*.tres` (`CastleDef`): footprint size, wall height, towers, gate side, garrison mix per role, catapults, biome weights.
   - `content/humans/*.tres` (`HumanDef`): role, health, `armour` and `breath_resist` ratios, weapon (melee damage, reach, interval, or a missile ability), speeds, sight, morale, colours, mounted or not.
   - Horses are `FaunaDef`s with a horse body.
   - Adding a castle style or a soldier kind needs no core code.
5. **Garrisons are numbers until a player is near.**
   - A castle keeps counts per role.
   - Units are spawned within ~600 m of a player and folded back into the counts beyond ~900 m (the territory radii).
   - Live humans are capped at ~60. Brains think 4/s with the fauna throttling.
6. **Mounted units** are two creatures linked by `mount_id`. The horse moves and the rider is drawn on it. If the rider dies, the horse turns wild and flees. If the horse dies, the rider fights on foot.
7. **Armour is a ratio.** Knights are tough through `HumanDef` numbers alone (rule 5), with no special-case code. A shield is a frontal arc with a block ratio.
8. **Raids.**
   - A raid targets a built nest with a live (not cleared) castle within ~1.5 km.
   - The next raid comes 2–4 in-game days later, drawn from the seed, the castle and the nest.
   - Group size = base + level × factor, × the difficulty ratio, capped by the living garrison.
   - With no player within range of the nest, a rule class settles the raid off-screen: mate strength against raid strength, which may cost an egg or a young.
   - Raids stop for good when the castle is cleared.
9. **Regrowth.**
   - While at least one human lives there, a castle gains about one human per in-game day per surviving group (a group = 4 units of a role), up to its `CastleDef` size. Knights come back last.
   - A cleared castle (every human dead) is a ruin for good.
10. **Saves.**
    - A new `castles.json` kind in `WorldSave` and `SaveMigrations.STEPS`. A missing file means every castle is untouched.
    - It stores only differences from the seed, per castle id: garrison counts, segment damage, a cleared flag, the regrowth clock, and raid timers per nest.
11. **Network.** Castle sites are known on every machine. Only castle state is sent (garrison size, segment health, cleared, as a versioned record), the `EntitySync` way, within ~1500 m. Units go through the fauna roster and states.
12. **Play as a human (Phase 22).**
    - The player stops being always a `Dragon`. `NetPlayer` holds a body (`Dragon` or `HumanBody`), and spawn, snapshot, move check, combat targets and HUD read through it.
    - Part A is that refactor alone, with no gameplay change. About 28 files use `player.dragon`/`local_dragon` today.
    - Weapons are data (`content/weapons/*.tres`). Bow and crossbow reuse the Phase 17 projectiles.

## Performance budget

- **Live humans and horses:** ≤ 60 near players. Each costs about what an animal costs (≤ 4 µs a tick).
- **Castle meshes:** built only within draw range, one static mesh per castle plus one per broken segment's rubble, and a few draw calls each.
- **Castle state sync:** only on change, reliable.
- The frame (8 ms avg) and server (`perf_full` < 60 ms/s) budgets in `DECISIONS.md` must still hold. `perf_server` gets a castle in range in Phase 16.

## Testing

- Every rule class gets a unit test: `CastleSites`, the layout builder, `HumanBrain` choices, `RaidRules`, regrowth, armour.
- Every player-facing feature gets a scenario: `castle`, `garrison`, `siege`, `cavalry`, `knight`, `castle_clear`, `raid` and `raid_offline`.
- `Scenario.wants_castles()` (off by default) keeps older scenarios as they are.
- Console commands come with each phase: `castles`, `tpcastle`, `castle info`, `castle regrow`, `raid now`, `raid info`, and spawn commands for each unit.
- Quick checks only (`tools/check.sh <scenarios>`, plus `mp` when networking changes). The owner play-tests.

## As built — Phase 15

### Task 1: `CastleSites` (2026-11-16)

- `src/world/castle_sites.gd` (rules) and `src/world/castle_site.gd` (one castle). `World.castle_sites()` makes it on first use, with the nests (`World.nest_points()`) and `World.territories()` (moved there from `WildDragonService.map()`).
- Cells of 2.5 km; 75 % of cells try. A jittered 80 m grid over ±1000 m round the cell's middle (so castles are ≥ 500 m apart); the flattest spot passing every check wins.
- Checks: no cave mouth at the middle; biome plains, forest or coast at the middle; ≥ 400 m from every species nest; a 5 × 5 ground grid over the turned 56 m footprint, all ≥ 4 m above sea and rising ≤ 8 m (stops early past the best rise so far); no lair within 400 m (last, it is dear).
- A site: `id` ("x_z" of the cell; the save and network key), `centre` (on the plinth's top), `yaw` (any angle), `footprint` (56 m), `ground_low`/`ground_high`, `base` (= high + 0.3 m), `biome`, `layout_seed`.
- Queries: `site_of(cell)`, `by_id`, `near(from, radius)` (nearest first), `nearest`, `covering(x, z, margin)` (only cells already worked out, cheap enough for every plant).
- Seed 1, 9 × 9 cells round the middle: 37 castles (46 %), 2.7 ms a new cell. Most stand on 5–8 m of rise: the plinth is a real stone base on its low side.
- Test: `tests/unit/test_castle_sites.gd`.

### Task 2: `CastleDef` and `CastleLayout` (2026-11-16)

- `CastleDef` (`src/world/castle_def.gd`, kind `castles`): see `docs/ADDING_CONTENT.md`. Two styles: `castle` (56 m, walls 9 m, a side tower on each plain side, two gate towers, keep 14 m × 20 m high, 2 catapults; plains and coast 2, forest 1) and `fort` (40 m, walls 7 m, corner towers only, keep 10 m; forest 3, plains and coast 1). Seed 1, 9 × 9 cells: 19 of each.
- `CastleSites` now takes the styles: the biomes castles are built in are the styles' weighted biomes (no list in code), the footprint checked is the biggest style's, and each site picks its style (`CastleSite.def`) with a roll drawn before the spot search.
- `CastleLayout.build(def, layout_seed)` (`src/world/castle_layout.gd`) gives `CastleSegment`s (`src/world/castle_segment.gd`) in the castle's own frame: origin on the plinth's top at the middle, y up. `CastleSite.transform()` puts it in the world (a turn of −yaw about up, matching `covers`).
  - Corner towers on the footprint's corners; tower centres and the wall centre line are `footprint / 2 − tower_size / 2` from the middle.
  - The gate on a seeded side, in its middle: one `gate` segment of three boxes (two pillars, a lintel over the opening), as deep as a tower, 2 m over the walls; flanking towers if the style has them. Side towers evenly along the other three sides.
  - Wall runs fill what is left of each side, cut into equal pieces ≤ `wall_piece`. Each piece's top middle is a `wall_walk` spot (archers, Phase 17).
  - The keep at the back (opposite the gate), `keep_gap` from the back wall, shifted sideways by a seeded amount.
  - `courtyard` (inside the walls) and `spots`: a 4 m grid of open ground ≥ 1.5 m from anything solid. `catapult_spots`: the open spots nearest the inner corners, from a seeded corner, ≥ 6 m apart, not in front of the gate.
  - Segment `index` is the key of its health for saves and sync (Phase 20). Health per kind from the style.
  - Boxes are axis-aligned in the castle's frame; collision (task 3) uses them as they are.
- Tests: `tests/unit/test_castle_layout.gd` (both styles × 24 seeds: inside the footprint, no overlaps, closed ring, open gate with a lintel, gate on every side, keep at the back, courtyard spots, catapult spots).

### Task 3: meshes, collision, flora (2026-11-16)

- `CastleMeshes` (`src/world/castle_meshes.gd`, plain class): one flat-shaded, vertex-coloured mesh per castle in its own frame.
  - The plinth: the whole footprint from the top (y 0) down to 1.5 m below `ground_low`, a darker stone.
  - Walls: battlements (1 m merlons, 1 m gaps) on the outer edge; towers on all four edges plus an arrow slit in each face; the gatehouse on both edges, with a half-raised wooden portcullis under the lintel (mesh only; the opening stays open); the keep has two rows of slits and a pyramid roof (`roof_color`, rise 0.45 × its width).
  - Seed 1: castle ~2900 triangles, fort ~1600.
  - Rubble (`rubble_boxes`, seeded by the layout seed and the segment's index): a low mound over 85 % of the segment's ground and 4–14 tumbled blocks, higher in the middle, at most 0.3 × its height or 3.5 m. `build(site, broken)` and `collision_boxes(site, broken)` take broken segment indexes (Phase 20 fills them in).
- Collision: `collision_boxes` (plinth + the layout's boxes, or rubble) and `collision_hulls` (the keep's roof) on one `StaticBody3D` on the terrain layer, so the dragon's ground rays and landing work on walls. Battlements and slits are not solid.
- `CastleView` (`src/world/castle_view.gd`): one castle node at `site.transform()`, the body at once, the mesh on first `set_drawn(true)`; `set_broken` rebuilds both.
- `CastleLayer` (`src/world/castle_layer.gd`, `World.castle_layer`, every machine): 4 times a second, castles within 500 m of a terrain viewer that needs collisions are made (solid); within the draw range of the camera (1800 m × the view distance option, at most the terrain's view distance) they are also drawn; freed 200 m past either. `wanted_views` is the static rule (tested). Perf section `castles`.
- Flora: `FloraScatter.scatter(..., castles)` skips plants within 2 m of a footprint. `FloraScatter.castles_for(sites, cell)` → `CastleSites.touching(rect, margin)` works out the castle cells on the main thread; the flora layer hands the list to its worker. `FloraFinder.castles` (server edible plants; combat's trees and givers) and `World.flora_in_cell_at` pass the world's castles too, so plant indexes agree everywhere.
- Seen with the renderer (seed 1, fort `-1_0` in a forest): it sits on its plinth with trees round it and none inside; the dragon dropped on a wall stands on its top (22.97 m, wall top 22.97 m).
- Not yet: fauna and terrain digging ignore castles (animals walk through walls; a dig aimed at a wall carves the ground behind it). Humans (Phase 16) need castle-aware ground.
- Test: `tests/unit/test_castle_meshes.gd`.

### Task 4: console, scenario, wiki (2026-11-16)

- `CastleCommands` (`src/world/castle_commands.gd`, registered by `Main` with the world commands): `castles [radius]` (6 km by default; id, style, biome, distance, compass way with −z north, "[in scene]"), `tpcastle [id|nearest] [yard|wall|tower|gate|above]` (`place_of`: the courtyard spot nearest the gate, a wall piece's top, a corner tower's top, 8 m outside the gatehouse on the ground, 60 m over the middle), `castle info [id]`.
- `CastleLayer.ensure(id)` makes a castle solid at once and keeps it 5 s (`PIN`) whatever the ranges, so a teleport onto a wall never falls through (a client's teleport is a round trip to the server).
- Scenario `castle`: nearest castle on seed 1 is the fort `-1_0`, 1.5 km SW of the start. The dragon stands on its wall top (22.97 m) and on the plinth in the courtyard (15.97 m, top 16.0); no plants on the footprint (295 within 30 m round it); drawn only with a renderer; freed 9 km away. With the renderer: three screenshots.
- Wiki: `docs/wiki/castles.md` (with a `castles` table generated from `content/castles` by `tools/wiki.sh`), linked from the README, `world.md` and `console.md`.


## Phase 20 addendum: breaking castles and regrowth

Goal: a dragon can knock a castle down piece by piece, a castle whose people are all dead is a ruin for good, and one with survivors fills up again slowly. Owner choices (umbrella decisions 1, 9, 10): walls break into rubble; regrowth one human a day per surviving group, knights last.

### Segment health (task 1)

- **State.** `CastleWalls` (plain class, one per castle, server): segment index → damage taken, and a `version` that goes up with every change (task 2 sends and saves it). A segment breaks when its damage reaches its `CastleSegment.health`; it stays broken (no mending in this phase; regrowth refills people, not stone).
- **The broken set lives on the site.** `CastleSite.broken` (segment index → true) is runtime state on every machine: the server's `CastleWallService` sets it, clients get it by sync (task 2). Everything that reads a castle's shape reads it: `CastleGround.stand` (rubble tops instead of the wall), `CastleView` / `CastleLayer` (collision and mesh), projectiles. `CastleSite.rubble(seg)` caches the rubble boxes (seeded, the same everywhere).
- **What breaks stone (rule 5, ratios as data):**
  - `AbilityDef.stone_ratio`: the share of an ability's damage that stone takes. Fire breath 1.0 (20 a second), frost 0.6, water jet 0.3, rock spit 2.0 (90 a shot), catapult stone 2.0, arrow 0.
  - `CastleDef.claw_ratio` (0.5 both styles): a claw strike does `claw_damage × claw_ratio` to every segment in its arc. Bites do nothing to stone.
  - Both × the player's `damage_dealt` world ratio (NPC dragons 1).
  - An adult breaks a castle wall piece (400) in ~20 s of breath (about 2 bars), ~5 rock spits or ~33 claw strikes; the keep (1200) is a long job.
- **Hit tests.** `CastleStrike` (plain static rules) works in the castle's own frame: the closest point on a segment's boxes to the claw's chest (the claw arc test with that point), to points along the breath's axis (the cone test), and to a shot's landing point (the splash test).
- **Shots stop at walls.** The server's projectile flight now also stops a shot inside a standing segment or the plinth. A shot by a garrison's human or catapult passes through its own castle (they shoot over and out of it); it stops at any other. A stone or rock spit that lands next to a wall (within its splash) hurts it too.
- **Breaking.** `CastleWallService.hit(site, seg, amount, by)`:
  - Segment broken → `site.broken`, the castle's view rebuilt at once (collision and mesh), a `rock_crash` cue.
  - **Humans on a fallen section fall.** Every live creature over the segment's ground and more than 0.5 m above its rubble drops onto the rubble and takes `CastleStrike.fall_damage`: 10 % of its full health per metre past 2.5 m (a 9 m wall: ~45 %; a tower: ~65 %). The dragon that broke it is the killer (XP).
  - A dragon standing on it falls with the collision.
- **Console:** `castle walls [id]` (each segment's health), `castle hit <index> <amount>`, `castle break <index|all>` (server).
- **Tests:** `tests/unit/test_castle_walls.gd` (damage and break, ratios, hit tests, rubble ground, fall damage); scenario `castle_break` (an archer on a wall piece; claws and spit break it, the archer falls and is hurt; the dragon lands on rubble).

### As built — task 1 (2026-11-18)

- As above. New files: `src/world/castle_walls.gd`, `castle_strike.gd`, `castle_wall_service.gd` (`Session.castle_walls`); hooks in `CombatService.claw` (players only; a claw that hits stone knocks nothing off plants), `AbilityService._breath_hits` (players and NPC dragons), `_fly` and `_impact` (stat `stone_hits`). `CastleSite.broken`, `rubble()`, `to_local()`; `CastleLayer` keeps each view's broken set in step with its site's.
- Scenario `castle_break` (seed 1, fort `-1_0`): 25 claw strikes break a wall piece (300); the archer on it fell 5.6 m onto rubble at 17.4 m (wall top 23.0) and kept 32 of its health; 4 rock spits break the next; 3 s of fire take 60; the dragon lands on the heap.
- Not yet (done in task 2): clients did not get the broken set, and it was not saved.

### As built — task 2 (2026-11-18)

- **Sync.** `EntitySync._sync_castles` sends every castle with a garrison or wall damage (the union of both) within 1.5 km, when either version changed: `[id, {role: count} or null, garrison version, {"index": damage}, walls version]` (`castle_record`; `PROTOCOL_VERSION` 21). A client's `apply_castle_record` keeps what a record does not carry (a walls-only record leaves the garrison) and, when the walls version is new, calls `CastleWallService.set_damage`, which sets `CastleWalls.damage` and works out `CastleSite.broken`; the view rebuilds (collision and mesh). Breaks on a client make no fall (the server moves the creatures) and their sound is the server's `rock_crash` cue.
- **Saves.** `castles.json` format 2: `{id: {"garrison": {...}, "walls": {"index": damage}}}`; a castle hit but with its full garrison has only `"walls"`. `SaveMigrations._castles_1_to_2` gives format-1 castles `"walls": {}`. `Session.save_world` adds the walls to `GarrisonService.to_save()` (`CastleWallService.add_to_save`); `_apply_save` loads them at once (`from_save`, by site id) so a castle is rubble before anyone comes near.
- Tests: `test_castle_walls` (record round trip and bad entries, `set_damage`, `add_to_save`, the sync record, `castles.json` keeps walls), `test_save_migrations` (castles 1 → 2), scenario `castle_break` (save, clear, load: rubble and wear come back), mp test (BotA sees a wall the server breaks as rubble).

### As built — task 3 (2026-11-18)

- **Cleared.** `CastleGarrison.cleared`, set by `check_cleared()` the moment no human is left (`humans_left()`: not catapults, not horses; a style without humans is never cleared). `GarrisonService.died` calls it after a garrison death and queues the id (`take_cleared`); `FaunaService._apply` then calls `castle_cleared(site)`: `CastleDef.clear_xp` (fort 200, castle 400) × the world's XP ratio to every live player within `GarrisonService.ENTER` (600 m), and the HUD line "Fort cleared: every soldier is dead. It is a ruin for good. +200 XP".
- **What is left.** The stable's live horses go wild (`MountRules.go_wild`, then released like a riderless horse); the rest of the stable count is struck off. Catapults stay (crewless, they do nothing; they can still be broken for XP). Nobody spawns there again.
- **Saves.** The castle's record gets `"cleared": true` (no format change; missing = false). A cleared record sets every human and horse count to 0 on load, whatever the counts say. `garrison empty` (console) also clears (no XP); `garrison fill` takes it back.
- **Not synced.** Clients see the counts at 0 in the castle record; nothing on a client needs the flag yet.
- **Console** `castle clear` (server): the local dragon kills every live human of the nearest castle, striking the unspawned ones off first (`GarrisonService.drop_unspawned`).
- Tests: `test_garrison` (cleared on the last death, once; horses wild; catapults stay; save round trip; a cleared record with counts; `fill`/`empty`; `drop_unspawned`), scenario `castle_clear` (seed 1, fort `-1_0`: 11 kills then `castle clear` for the last; 665.6 kill XP + 200; the message; away and back: empty; save round trip).

### As built — task 4 (2026-11-18)

- **Rule.** `CastleGarrison.grow(days)`: while `regrowing()` (not cleared, a human left, someone short), `groups()` = ⌈humans left / 4⌉ humans a day, recounted after each; `regrow` holds the progress to the next (0..1). `regrow_one()` adds the first short role in `roles()` order (footmen first, knights last; never catapults), and a horse with a mounted man while the stable is short; the spare horses come last.
- **Clock.** `FaunaService` calls `GarrisonService.regrow(days)` once a second with the in-game days passed (`WorldClock.rate()` / `day_length`); it regrows every known garrison and first makes the ones only saved (site found by id). Regrown humans near a player spawn at their posts on the next `update` (they appear there; no march in).
- **Saves.** `"regrow": progress` in the castle's `castles.json` record (missing = 0; not for a cleared one).
- **Console.** `castle regrow [days]` (server, nearest castle; the clock does not move); `garrison` shows "regrowing N a day".
- Tests: `test_garrison` (one a day per group, recounted; order with knights last and horses with riders; none when cleared; saved; a saved castle regrows unseen; regrown men spawn), scenario `castle_clear` (a cleared castle does not regrow; `garrison fill`, all but two archers killed: a world-clock day at 200× brings a footman in ~6.5 s and he stands in the castle; `castle regrow 1` one more; `castle regrow 30` back to full with its knight).
