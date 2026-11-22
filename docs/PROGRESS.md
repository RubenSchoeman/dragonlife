# Progress

## Resume prompt

Paste this after `/clear` to continue:

```
Continue DragonLife. Read docs/PROGRESS.md first. If I have given new play-test feedback (docs/PLAYTEST.md), apply it first, one task per item. Otherwise continue Phase 28 (defending farms, travel and regrowth) with task 4 (console, scenarios farm_defence and castle_refill, mp, balance, wiki), then the full check: its plan is in docs/design/farms.md, "Phase 28 — defending farms, travel and regrowth (plan)", and tasks 1–3 as built are under "As built — Phase 28". Quick-test each task (tools/check.sh <scenarios>, add mp when networking changes), commit each task and update the docs. Tell me when to clear the context again.
```
## Current phase

**Phase 28 — Defending farms, travel and regrowth: tasks 1–3 of 4 done (2026-11-22).** Task 3: farms regrow the castle. A castle with no soldier left is only **empty** while a farm of it has a farmer (`CastleGarrison.is_empty`, `check_cleared(farms_held)`; no raids or sallies, keeps its horses, message "Every soldier of the fort is dead. Its farms will send new ones."); the last farmer gone makes it a ruin (XP as before; `GarrisonService.check_ruins` each update). Levy: each farm with ≥ 2 farmers sends one recruit a day while the castle is short (footmen, archers, then mounted roles once 4 are there; `levy` saved); near a player the recruit walks up the farm road (`GarrisonService.recruits`, party `RECRUIT`), else it is counted at once; killed on the way: nothing. Farmers and pen heads regrow one a day with ≥ 2 left (`"farmer_regrow"`, `"pen_regrow"` in farms.json). castles.json format 4: old cleared castles get `"farms_emptied"` (their farmers struck off once on load). `castle clear` kills the farms' farmers too. Test `test_levy`; wiki castles.md, farms.md. Quick check (1029 unit tests; castle_clear, garrison, raid, raid_offline, road) passed. Next: task 4.

**Phase 28 — Defending farms, travel and regrowth: tasks 1–2 of 4 done (2026-11-22).** Task 2: farmers carry loads to the castle store by road (`CarryRules`: 10:00 and 15:00 when the store holds ≥ 10 units, up to 60 kg, most-held goods first; `FarmerBrain` job `CART`: barn → road → castle gate → back; a dragon before it leaves puts the load back, on the road it runs on; killed: lost, folded: delivered); off-screen loads shipped at each hour since `FarmWork.carried` (saved; the first look sets it to now); castle store `CastleDef.store_capacity` (fort 300, castle 500) in `GarrisonService.stores`, saved as `"store"` in castles.json (optional keys, no format bumps); console `castle store`, `farm cart`; test `test_carry`; wiki "Carts to the castle". Quick check (1017 unit tests; crops, farm_store, road, garrison) passed. Next: task 3 (farms regrow the castle).

**Phase 28 — Defending farms, travel and regrowth: task 1 done (2026-11-22).** Plan: `docs/design/farms.md`, "Phase 28" (written 2026-11-22). Task 1: the farm alarm (a farmer or pen animal running from a dragon within 80 m; `farm_alarm` event, once per 5 s a farm) makes the farm's castle send a sally (`SallyRules`, `SallyService`, `CastleDef.sally_max` fort 4 / castle 6; negative party ids through `GarrisonService.send_raid`) down the road (`RoadFollow.march`); it fights what it sees round the farm and marches home 20 s after the dragon is gone (counted from arrival), or folds home with nobody near; farmers out on the fields (or with the house broken) run round the terrace and down the road to the castle and are folded there; console `farm alarm|sally`; test `test_sally`; wiki "Defending farms". Quick check (unit + crops, farm_store, raid_march, road, garrison) passed. Next: task 2 (carts to the castle store).

**Phase 27 — Farm store and broken farms: done (tasks 1–4); owner play-test pending.** End-of-phase full check (2026-11-22): 1003 unit tests, 99 scenarios, mp test (server + 3 bots) and export smoke all passed (68 min 20 s). Plan: `docs/design/farms.md`, "Phase 27" (written 2026-11-22). Task 1: `GoodDef` (content kind `goods`, 12 goods with units in portions; foods `milk`, `eggs`); registry checks crop yields and animal produce are goods; wiki goods table. Task 2: `FarmStore` (capacity by style: farm 120, dairy 100, grain 160; most filling eaten first) replaces the barn tally; `farms.json` format 3 (barn → store migration); `PROTOCOL_VERSION` 29; console `store`, `store add|take`; mp test checks the store in the record. Task 3: farm buildings, fences and the well have health (house 300, barn 400, well 150, fence 60) through `FarmBuildingService` (CastleWalls per farm); `AbilityDef.wood_ratio` (fire 2, frost 0.8, water 1, rock spit and catapult 1.5; claws 0.6); registry: every damaging elemental attack hurts stone and wood; broken pieces are low charred heaps (walk-through); a broken pen lets its animals out, a broken house sends farmers running; saved and synced; console `farm walls|hit|break`. Task 4: `StoreRaid`: a dragon eats the store standing in a broken barn, or by the door when small (hatchling/juvenile); scenario `farm_store`. Quick checks after each task passed.

**Phase 26 — Crops and farmers: done (tasks 1–4); owner play-test pending.** End-of-phase full check (2026-11-21): 987 unit tests, 98 scenarios, mp test (server + 3 bots) and export smoke all passed (67 min 37 s). Plan: `docs/design/farms.md`, "Phase 26" (written 2026-11-21). Task 1 (2026-11-21): `CropDef` (content kind `crops`: wheat, barley, cabbage, carrot, turnip) and crop foods; `PlotState`, `FieldRules` (stubble → ploughed → sown → sprouting → growing → ripe; plough, sow, water, harvest; spoil; a dragon's meal; off-screen work-out event by event), `FarmWork` (a farm's plots, farmers, barn; untouched farms not saved). Test `test_field_rules`. Task 2 (2026-11-21): `FarmWorkService` (farms within 1.5 km kept current), `farms.json` format 2 (plots, farmers, barn), farm state record carries the fields (`PROTOCOL_VERSION` 28), plants drawn (`FieldMeshes`, `FieldView`, `FarmLayer.fields`, `Session.farm_fields`). Tests `test_farm_work`, `test_world_save`; scenario `crops` part 1. Quick check (unit + farm, farm_animals, save_reload, crops, mp) passed. Task 3 (2026-11-21): `farmer` content (pitchfork, straw hat), `Creature.State.WORK` and its pose, `FarmPaths`, `FarmerBrain` (jobs by urgency with claims, walk, work, carry to the barn, hide in the house from a dragon, in at night), farmers spawned by `FarmWorkService`; off-screen work not back-dated (`not_before`). Test `test_farmer`; scenario `crops` part 2. Quick check (986 unit + crops, farm, farm_animals, garrison, human_fight, mp) passed. Task 4 (2026-11-21): a dragon eats a field plot (`Session._feed_on_field`, `FarmWorkService.plot_at`); console `fields`, `field`, `field grow`, `farmers`, `barn`; scenario `crops` part 3 (eat a ripe wheat plot to stubble; a day away worked out; in at nightfall); fields worked out before farmers come back; `perf_server` with a farm in range (127 ms/s, 119 without; budget 150); mp test: a plot change reaches BotA; wiki "Crops and farmers" (crops table). Quick check (unit + crops, farm, farm_animals, berries, save_reload, mp) passed.

**Phase 25 — Farm animals: done (tasks 1–4); owner play-test pending.** End-of-phase full check (2026-11-21): 957 unit tests, 97 scenarios, mp test (server + 3 bots) and export smoke all passed (65 min 32 s). Plan: `docs/design/farms.md`, "Phase 25" (written 2026-11-21). Task 1 (2026-11-21): `cow`, `pig`, `sheep` (quadruped features `udder`, `snout`, `wool`) and `chicken` (new `bird` body: two legs, wings the view flaps while it runs) as fauna with no habitats (only in farm pens; registry checks both ways); meat foods `beef`, `pork`, `mutton`, `chicken_meat`; cries `cry_moo`, `cry_cluck`; game-scale masses (cow 90 kg: any adult carries one). Scenario `farm_animals` (part 1: the look, 3 screenshots); test `test_fauna`. Quick check (unit + farm_animals, fauna, farm) passed. Docs: `farms.md`, `DECISIONS.md` ("Phase 25"), `ADDING_CONTENT.md`, wiki `food-and-hunting.md` (generated). Task 2 (2026-11-21): pens: `FarmHerds` (counts), `FarmGround` (terrace, fences, ramp as a 0.25 m height grid; humans stand on farms too), `PenBrain` (graze in the pen, run to its far side, chickens scatter), `FarmAnimalService` (spawn within 600 m, fold past 900 m, cap 80; kills, strays and a broken pen's animals struck off and wild); `Scenario.wants_farms()`; console `farm animals`, `farm fence break`. Test `test_farm_animals`; scenario `farm_animals` part 2. Quick check (953 unit + farm_animals, farm, fauna, garrison, stable, road, human_fight) passed. Task 3 (2026-11-21): produce as data: `FaunaDef` "Produce" group (cow/goat milk, sheep wool, hens' eggs), `ProduceRules` (stock from the clock, capped; no record = full), `FarmHerds.produce` (saved with the counts); console `farm produce`, `farm take`; scenario `farm_animals` part 3. Quick check (955 unit + farm_animals, fauna) passed. Task 4 (2026-11-21): `farms.json` save kind (pens and produce of farms that differ from the seed), the farm state record (`EntitySync`, `PROTOCOL_VERSION` 27; clients' `farm animals`/`farm produce` read it); cow 90 kg (every adult carries any cow); scenario `farm_animals` part 4 (grab a cow and fly off with it; away and back, the dead and run-off stay gone), `save_reload` checks a farm through a save; mp test checks the record; a raid's struck-down count takes only the killing bite (it failed the mp test once). Wiki `farms.md` ("Farm animals"). Quick check (957 unit + farm_animals, save_reload, raid, farm, mp) passed.

**Phase 24 — Roads: done (tasks 1–4); owner play-test pending.** End-of-phase full check (2026-11-21): 944 unit tests, 96 scenarios, mp test (server + 3 bots) and export smoke all passed (64 min 34 s). Task 4 (2026-11-21): `RoadFollow` (`src/humans/road_follow.gd`): a human on a road keeps to its drawn line (aims 4 m ahead of the nearest point, walks onto the line first when over 6 m off, out of its castle's gate by `HumanBrain.route`), goes `HumanDef.road_speed` 1.2 × walk or run on it, fights a dragon in sight then walks on, sees dragons round where it is, and at the end makes that its home; Creature fields `road`, `road_id`, `road_at`, `road_run`, `road_half` (server only, not sent or saved). Nobody is sent along roads by the game yet (Phase 27); no road speed for the human player (backlog). Console `RoadCommands`: `roads [radius]`, `tproad [id|nearest] [a|b|middle|<0..1>]`, `road info [id]`, `road walk <role> [run] [id]`. Test `test_road_follow`; scenario `road` (the fort's farm road and the nearest castle road with a way, `-1_1|-2_2`: no cliff, no water past a 0.47 m ford, no plants, the dragon stands on it, a footman runs 123 m in 18 s within 1 m of the line and stops at the farm's gate, a walker 1.68 m/s; 3 screenshots with the renderer). Quick check (944 unit + road, farm, human_fight, garrison, riders) passed. Docs: `farms.md` (task 4), `DECISIONS.md`, wiki `farms.md` ("Roads", console), `console.md`. Task 3 (2026-11-21): road ribbons: `RoadMeshes` (resampled every 2 m, 8 cm over the shape, sunk 0.5 m verges; castle roads 3.4 m gravel, farm tracks 2.6 m earth; 96 m pieces, ~0.7 ms each; a 2 m step over dug ground left out), `RoadView`, `RoadLayer` (`World.road_layer`, drawing machines only: roads within 800 m × view distance option, routed on workers, pieces built nearest first one a frame, rebuilt on a dig; perf section `roads`); `RoadEdge.a_foot`/`b_foot`/`drawn_line`/`width`; `RoadNet.candidates(rect)` (search boxes, cached per 256 m tile), `castle_roads_of`, `near` by the routed way, `distance_to_line`; `World` polls the net each frame. Flora: a plant on a road stays in its cell's list with scale 0 so plant indexes never depend on routing (`FloraScatter.roads_for`, `routes_ready`; the flora layer holds a cell until its roads are routed; `FloraFinder.roads` skips them and does not cache early cells). Test `test_road_meshes`; quick check (936 unit + farm, castle, flora, save_reload) passed. Seen with the renderer (farm scenario): an earth track from the farm through the forest to the fort. Docs: `farms.md` (task 3), `DECISIONS.md`, wiki `farms.md` ("Roads"). Task 2 (2026-11-20): `RoadRoute` (`src/world/road_route.gd`): A* on 32 m cells (water, slope) for a corridor, then on 8 m cells inside it (step midpoints checked, yards closed, fields ×4, weighted 2.5), straightened, corners rounded, points every 6 m on the ground; `RoadNet.route_of` / `request_route` (worker) / `poll` / `wait_all`; `RoadEdge.points`, `has_way`, `length`. Seed 1: 30 ms a road on average (long castle roads up to ~150 ms, over the 20 ms plan; once, on a worker), 1.09 × straight; 9 of 35 castle roads cross the sea and have none (no bridges). Test `test_road_route`; quick check (926 unit + farm, castle) passed. Docs: `farms.md` (task 2), `DECISIONS.md`. Task 1 (2026-11-20): `RoadNet` / `RoadEdge` (`src/world/`, `World.road_net()`): a road from each castle to each of its farms, and between castles ≤ 4 km apart with no third castle nearer to both (relative neighbourhood graph, instead of the planned "two nearest": symmetric, needs only castles within 4 km); ends 3 m past each gate ramp's foot, on the ground; id `<a>|<b>` in string order, the same object from either end; `roads_of`, `road_of_farm`, `neighbours`, `by_id`, `near`. Seed 1 (7 × 7 cells): 2.5 castle roads a castle. Test `test_road_net`; quick check (920 unit + castle, farm) passed. Docs: `farms.md` ("As built — Phase 24"; decision 4 updated), `DECISIONS.md` ("Phase 24").

**Phase 23 — Farm sites and buildings: done (tasks 1–4); owner play-test pending.** End-of-phase full check (2026-11-20): first run spoiled (I edited `world.gd` mid-run for Phase 24 task 1, so every later scenario failed to load `World`; `ability_ice` passed rerun alone); rerun after Phase 24 task 1's commit (67 min): 920 unit tests, mp test (server + 3 bots) and export smoke passed; all scenarios passed but `knight` (an adult could not kill the knight; it ended stranded by a river). Cause: f3fe1b6 (a bite takes what is nearest the aim dot, 2026-11-19) — the scenario only turned the dragon, never aimed the dot, so it bit the horse at rest pitch instead of the rider beside its teeth. Fixed in the scenario (aims at whichever of rider and horse is nearer the teeth); quick check (920 unit + knight) passed. Farms, roads and the human economy planned 2026-11-19 as Phases 23–28 (see "Farms, roads and the economy: planned" below). Task 1 (2026-11-19): `FarmSites` / `FarmSite` (`src/world/`, `World.farm_sites()`): each castle's farms (`CastleDef.farms_min`/`farms_max`: castle 2–3, fort 1–2) on 7 rings × 28 spokes 150–350 m out, flattest first, ≥ 120 m apart, nearer their own castle than any other by 120 m, dry way to the castle, clear of caves, nests and lairs; the yard is a 32 m earth terrace up to 6 m tall on its low side, its front facing the castle; id `<castle id>/<n>`. Seed 1: 28 farms round 21 castles; fort `-1_0` has 1. `CastleSites.lair_near` is public. Test `test_farm_sites`; quick check (unit + castle) passed. Docs: `farms.md` ("As built — Phase 23"), `DECISIONS.md` ("Phase 23"), `ADDING_CONTENT.md`. No player-facing change yet (nothing drawn), so no wiki change. Task 2 (2026-11-19): `FarmDef` (content kind `farms`: `farm`, `dairy`, `grain`; pens as kind → heads, plots, crop weights, farmers, building health; animal and crop ids unchecked until Phases 25–26); `FarmLayout` (`src/world/farm_layout.gd`): yard fence with a front gate and a clear lane, barn and house in the back corners (seeded mirror), fenced pens with one inner gate (`FarmPen`), the well, people spots, doors; pieces pulled to the yard's corners and edges on a 1 m grid; all `CastleSegment`s. `FarmSites.plots_of` lays `FarmPlot`s on the terrain round the yard (≤ 3 rings, gentle, dry, off the lane to the castle). Seed 1: 13 farm, 9 dairy, 6 grain; all 274 plots wanted found. Tests `test_farm_layout`, `test_farm_sites`; quick check (905 unit + castle) passed. Docs: `farms.md`, `DECISIONS.md`, `ADDING_CONTENT.md`; nothing drawn yet, so no wiki change. Task 3 (2026-11-19): `FarmMeshes` (terrace with earth top, gate ramp, post-and-rail fences, plastered house and wooden barn under gabled roofs, well, furrowed plots draped on the terrain; ~2800 triangles), collision (terrace, boxes, ramp and roof hulls), `FarmView` / `FarmLayer` (`World.farm_layer`: solid within 400 m of a viewer, drawn within 1200 m × view distance, `ensure`); flora skips yards, ramps and plots everywhere (`FloraScatter.farms_for`). Seen with the renderer on seed 1. Test `test_farm_meshes`; quick check (913 unit + castle, flora, berries) passed. Not yet: creatures walk through terraces (Phase 25 needs farm ground). Task 4 (2026-11-19): `FarmCommands` (`farms`, `tpfarm [id|nearest] [yard|barn|house|field|gate|above]`, `farm info`); scenario `farm` (seed 1, farm `-1_0/0`: lands on the terrace, the barn's ridge and a field; no plants on it; drawn only with a renderer; freed far away; 3 screenshots); wiki `farms.md` (generated `farms` table), a Farms column in the castles table, links. Quick check (913 unit + farm, castle) passed.

**Phase 22 — Play as a human: done (tasks 1–5); owner play-test pending.** Full check at the end of Phase 22 (2026-11-19): 887 unit tests, 93 scenarios, the mp test (now with the human bot BotH) and export all passed but `menu_flow` (63 min 11 s); `menu_flow` had been broken since task 4 (the dig key's label became "Dig; human: get on / off a horse"; the test now reads the label from `KeyBindings.LABELS`) and passes on its own. Design note `docs/design/human_player.md` (2026-11-19: all five parts in detail). Task 5 (2026-11-19), humans vs dragons: a dragon's bite (nearest of animal, dragon, human to the teeth), claw, breath and shots hit a human player as a ball (`HumanBody.hit_radius`: 0.45 m, mounted the horse's); `CombatService.human_targets` (NPC/wild dragons always, a player's dragon with `pvp` > 0), `hurt_body(target, amount, from, attacker)` (attacker's ratios, block, horse share with the killer, kill XP: `LevelRules.human_player_kill_xp` = a footman's; an NPC counts the kill), `bite_would_reach_human`, `claw_would_hit_human`; fire breath sets a human burning (`_affect_human`, `_burn` for any body); dragon shots touch and splash humans (`_shot_humans`); `NetPlayer.human_hits`. Wild/NPC dragons' brains still do not pick a human as a foe (decision). XP for a human: `Experience` moved to `PlayerBody`; `give_xp` on any body (a human's level-up line has no upgrade text), `give_xp_to_dragon` → `give_xp_to_body`; animal kills, dragon kills (`hurt_by`), whole days alive (`HumanBody.days`); kept through death; saved as optional `xp`/`days` in the human record; `player_xp` reaches a human (`PROTOCOL_VERSION` 26); HUD XP bar for both bodies (weapon line under it); the upgrade screen shows a human's level only; console `xp` for any body. Balance: `BalanceTable.humans` (console `balance humans [species]`), targets in `test_balance_table`; bow arrow 10 → 8 (fire juvenile 6 arrows / 8 s, adult 13 / 18 s; an adult kills a human in 3 strikes, 3 s of breath). Tests `test_balance_table`, `test_player_body`, `test_level_rules`; scenario `human_vs_dragon`; quick check (unit tests + human_vs_dragon, human_weapons, human_ride, human_walk, fight, dragon_combat, ability_fire, ability_earth, hud, xp, upgrade, upgrade_screen, archers; mp separately) passed; mp test: a third bot BotH (`--body=human`, started by `run_mp_test.sh` when the server writes `out/mp_server/want_human`): sees and is seen by BotA, shoots it, is bitten and clawed (PvP off: not), rides a tame horse and gallops (seen riding), the horse takes most of a claw, XP reaches its client, BotA kills it (kill XP), it comes back on foot with its XP, leaves. Wiki `playing-as-a-human.md` ("Humans against dragons", "XP"; weapons table), `levelling.md`, `console.md`; `DECISIONS.md`. Task 4 (2026-11-19), riding: `FaunaDef.rideable` (horse), `Creature.tame`; `RideRules` (`src/humans/ride_rules.gd`: tame + rideable + free + within 3 m flat, kinds index, trot 0.45 of the gallop, hit split 70 % horse, thrown = fall damage at 0.75 × speed, wade depth, saddle height, lance damage). `RideService` (`Session/Rides`): the use key (the `dig` action, E) gets on the nearest tame horse or off; a ridden horse leaves `FaunaSim` (a stable horse leaves its castle for good: `GarrisonService.take`) and the `HumanBody` carries it (`horse`, `horse_scale`, `horse_health`); getting off or dying puts it back as a tame creature; a dead horse leaves a corpse and throws the rider; deep water puts it off; the owner is told by RPC `mounted`. `HumanMotion.horse`: trot 6.75, gallop 15 m/s, accel 6, the horse's turn rate, goes the way it faces, no jump; riding rests the rider. `HumanBody`: mounted capsule, a horse `CreatureView` under the seated rider, `chest`/`eye` from the saddle, deep water refused, camera lifted. `CombatService.hurt_body` splits hits on a rider. `WeaponDef.use_on` (crossbow foot only), new `lance` (horse only, `couch`: hold to couch, one strike at ≥ 9 m/s of 30 × speed/gallop, checked every server tick by `WeaponService._lance`); `WeaponHand.mounted`, `couched`, `set_mounted`, switching skips unusable weapons; mounted blows reach `MountRules.REACH` farther. `DragonState` weapon bits 3–5, ride bits 6–7 (`PROTOCOL_VERSION` 25). Tame animals do not fear human players. Save: optional `human.horse`. Fix: a client's puppet human now shows received weapon states (`shows_states`, never set in Part C). HUD horse line; console `ride`. Tests `test_ride_rules`, `test_weapon_hand`, `test_human_motion`, `test_dragon_state`; scenario `human_ride`. Wiki `playing-as-a-human.md` (riding; weapons table gains "Used"), `controls.md`, `console.md`; `ADDING_CONTENT.md`; `DECISIONS.md`. Riding not yet tried by a client over the network (Part E's human bot). Task 3 (2026-11-19), weapons: content kind `weapons` (`WeaponDef`, `src/humans/weapon_def.gd`: sword + shield, spear, bow, crossbow; new ability `bolt`); `HumanPlayerDef.weapons`; `WeaponHand` (plain: switch 0.5 s, swing cooldown, bow draw/release with power, crossbow reload, block, `slowed`), `WeaponRules` (melee reach/arc, block factor, shot velocity, draw power). `HumanBody` turns input edges (Mouse 1 attack/draw, Mouse 2 block, new action `switch_weapon` X) into intents; `WeaponService` (`Session/Weapons`) applies them on the server's hand (stamina, hits: animals via `FaunaService.damage`, dragons via the new `CombatService.hurt_by` / `body_targets`; shots via `AbilityService.fire_from(..., human_player, damage)` — `Projectile.human_shooter`, `damage`, `hits_animals()`), a client also on its own hand and by RPC `request_weapon`. Friends (castle creatures, humans, catapults) are never hit. Blocking: `CombatService.hurt_body(target, amount, from)` (animal bites pass the biter; `blocked` counter). `DragonState` weapon index in flags2 bits 3–4 (`PROTOCOL_VERSION` 24); one `CreatureView` per weapon (`HumanBody.armed_look`, id `<look>+<weapon>`), `CreatureView.hold_attack` / `guard`, `BipedPose.guard` / crossbow aim, crossbow mesh; HUD weapon line (`Hud.weapon_line`); console `weapon`; `spawn` and `npc` work for a human. Weapon not saved (a life starts with the sword). Tests `test_weapon_hand`, `test_weapon_rules`, `test_dragon_state`; scenario `human_weapons`. Wiki `playing-as-a-human.md` (generated `weapons` table), `controls.md`, `console.md`; `ADDING_CONTENT.md`; `DECISIONS.md`. Not yet tested by a human client over the network (Part E adds a human bot). Task 2 (2026-11-19), the human player: `BodyDef` (`src/vitals/body_def.gd`: id, name and the vital numbers; `DragonDef` and the new `HumanPlayerDef` extend it; `Vitals` takes any `BodyDef`; new `swim_stamina`, `safe_forward_speed()`); content kind `players` (`content/players/human.tres`, look `footman`); `HumanMotion` (walk 1.6, run 5.5, jump 5 m/s ≈ 0.6 m, swim 1.4/2.4 at the surface, dive; exhausted walks); `HumanBody extends PlayerBody` (capsule, `CreatureView` of its look with `attached`); `PlayerBody` now holds `input`, `is_terrain_ready`, `submersion`, `mouth`. Session: `_add_human_player`, `_make_human`, `_update_human` (vitals by `VitalsActivity.of_human`, a jump's stamina on GROUND → AIR, fall damage, eating/drinking through the general `_feed`), `_respawn_human`, `human_spawn_point` (outside the gate of the nearest held castle within 3 km, else the world spawn), `spawn_human` RPC, `hello` carries the body kind (`PROTOCOL_VERSION` 23), `welcome` makes a human. Castle humans skip a human player (`"human"` in `target_record`); animals see it and their bites hurt it (`CombatService.hurt_body`). Main sets up camera (`DragonCamera.fit_human`), controller (`PlayerController` on any body), HUD (no ability bar) for either body; `tp` puts a human on the ground. `NetConfig.body_kind` (`--body=human`, scenarios `const BODY`), start menu "Play as" on New game and Join (`GameSetup`/`JoinSetup.body_kind`), saves: players format 6 (`_players_5_to_6`: `"body"`; optional `"human"` record beside the dragon's), the Load page shows "Human" and starts it as one. Tests: `test_human_motion`, `test_player_body`, `test_vitals_activity`, `test_human_brain`, `test_save_migrations`, `test_world_save`, `test_save_catalog`, `test_net_config`, `test_game_setup`; scenario `human_walk`. Wiki `playing-as-a-human.md` (new), `getting-started.md`, `console.md`; `ADDING_CONTENT.md`; `DECISIONS.md`. Quick check (unit tests + human_walk, dragon_walk, dragon_swim, save_reload, start_menu, new_game, death, hud, fight, garrison, human_fight, raid, mp) passed (10 min 21 s). Not yet tested over the network with a human client (the mp test has dragon bots only; Part E adds a human bot). Task 1 (2026-11-19), the body refactor, no gameplay, protocol or save change: `PlayerBody` (`src/net/player_body.gd`, `extends CharacterBody3D`; `Dragon extends PlayerBody`) holds `world`, `vitals`, `net_id`, `owner_peer`, `player_name`, `simulated`, `net_buffer` and the calls the session makes (`body_kind`, `capture_state`, `apply_state`, `apply_correction`, `teleport` — the yaw now defaults to NAN = as it faces —, `heading`, `fastest_speed`, `buried_point`, `move_refusal`, `target_record`, `hit_centre`, `body_size`). `NetPlayer.body` (`dragon` = `body as Dragon`), `MoveCheck.for_body`; `Session.bodies` beside `dragons`, `local_body` (`local_dragon` reads it), `_add_body` / `_remove_body`, `_set_local_body`, signal `local_body_ready` (Main sets up a dragon's camera and controls by `body_kind`); snapshots, puppets, move reports, corrections, the spawn message (`_send_spawn`), sound and blood listeners, interest, the animals' target list (`target_record`) and hit cues go through the body; dragon-only loops (vitals, growth, courtship, mothers, abilities, castle-clear XP, raid levels, saving the player record) skip a player without a dragon. Unit test `test_player_body`. Quick check (848 unit tests + dragon_walk, dragon_flight, fight, dragon_combat, hunt_sense, raid, save_reload, death, hud, blood, sound_cues, mp) passed (9 min 45 s). Next: Part B (task 2), see "Next task".

**Phase 21 — Raids on the nest: done (tasks 1–5); owner play-test pending.** Full check at the end of Phase 21 (2026-11-19): 839 unit tests, 89 scenarios, mp test and export all passed (59 min 56 s). The `raid_warning` scenario had been flaky since task 3 (the save rounds the raid time to 0.01 s; fixed in the test). Design note `docs/design/raids.md` (written 2026-11-19 from umbrella decision 8). Task 1 (2026-11-19): `RaidRules` (`src/humans/raid_rules.gd`, plain static rules): a built nest is raided by the nearest held castle (not cleared, a human left) within `CastleDef.raid_range` (1500 m), while the world ratio `raids` is over 0 (`eligible`, `raider`); the gap to the next raid is 2–4 in-game days hashed from the seed, castle, nest and raid count (`gap_days`, `next_time`); size = round((3 + 0.25 × level) × `raids`), at least 1, capped by the humans left minus a home guard of a quarter (`wanted`, `spare`, `group_size`; level = the highest of the nest's players, `level_of`). `CastleDef` "Raids" group (checked in `problems()`). New world ratio `raids` (easy 0.5, normal 1, hard 1.5; 0 = off); world save format 4 (`_world_3_to_4`: old easy/hard worlds get their preset's value, others 1). Tests: `test_raid_rules`, `test_world_settings`, `test_save_migrations`; quick check (unit + vitals, save_reload, start_menu, castle) passed. Wiki `survival.md` (difficulty table), `console.md`; `ADDING_CONTENT.md`; `DECISIONS.md` ("Phase 21"). Task 2 (2026-11-19): `RaidService` (`src/humans/raid_service.gd`, `Session.raids`, once a second): each built nest's raider gets a timer {castle, next, count} (a new raider starts afresh; the next raid counts from when the last came, so a long pause brings one raid); signal `raid_started` for task 3 (for now the raid is over at once). Saved in `castles.json` format 3 under the raiding castle (`"raids"`, `_castles_2_to_3`). Warning `CastleDef.raid_warning` 1 h before: `war_horn` sound 150 m off in the castle's direction for each online player of the nest (`Session.cue_heard_by`), a HUD line with the compass way (`RaidRules.compass`, north −Z), `BuiltNest.raid_warned` in the nest record (`PROTOCOL_VERSION` 22): the home marker turns red with a crossed sign and "Raid!". Console `raid [info|warn|now]` (`RaidCommands`). Tests `test_raid_service`, `test_raid_rules`, `test_save_migrations`; scenario `raid_warning`. Wiki `castles.md` ("Raids on your nest"), `console.md`; `ADDING_CONTENT.md`; `DECISIONS.md`. Task 3 (2026-11-19): the march: on a raid with a player within 600 m of the nest, `RaidService.march` sends a party (`GarrisonService.send_raid`: `RaidRules.party_roles` — footmen, archers, riders, knights; no catapults, horses or crews; free live men first, the rest spawned inside the gate, riders on stable horses), tagged `Creature.raid`/`raid_nest`/`raid_to`/`raid_home`, home = the nest, still counted in the garrison (folding the castle leaves them out). Targets (`FaunaSim._sense_raid`, `RaidService.ranks`): eggs and young, then the mate, then the nest's players, within 60 m of the nest; otherwise only a dragon within 8 m; nest eggs reach the sim as `raid_only`. `HumanBrain._raid`: fight (as at the castle) or march at a run (riders canter); a blocked raider walks along the bank, switching sides every 3 s. `RaidRules.turn_home`: half dead, struck down as many young as they number, nothing left at the nest, or `CastleDef.raid_time` 6 h after arriving (2x from the start); "The raiders turn for home" to the nest's players; back in the walls they are garrison again; nobody within 900 m: all fold home. The raid sign stays while a party is out; `raid info` shows the party. Tests `test_raid_march`; scenarios `raid_march` (new), `raid_warning`. Wiki `castles.md`, `console.md`; `ADDING_CONTENT.md`; `DECISIONS.md`. Task 4 (2026-11-19): off-screen raids: with no player within 600 m of the nest at raid time `RaidService.settle_away` spawns nobody; the party the castle would send (from its men not in the game, `GarrisonService.unspawned`) fights the mate by `RaidRules.settle` (strength = health × damage per second: a human `max_health / (1 − armour)` × `bite_damage / attack_interval`, the mate its health × (bite + claw) / 2 per 1.2 s, × `HOME_EDGE` 2; the winner loses 1 − √(1 − weaker/stronger); a beaten party loses each with 0.5, at least one; a beaten mate half its health, never under 10 % of full). A won raid takes the youngest egg or young (`RaidRules.victim`, `BroodService.take`, also out of the game); fallen raiders are struck off (`GarrisonService.strike_off`). The nest's players are told at once (`RaidRules.away_text`) or, when away, on their next time in the game (`BuiltNest.raid_news`, saved in nests.json as an optional key). A full fire mate beats a level-1 party (3 footmen) but drops to ~24 health and loses the next raid. Tests `test_raid_settle`; scenario `raid_offline` (new). Wiki `castles.md` ("While you are away"); `ADDING_CONTENT.md`; `DECISIONS.md`. Task 5 (2026-11-19): console `raid off` / `raid on [ratio]` (the world ratio `raids` through `setting`; `raid off` remembers the ratio; with raids off a party out turns for home, "raids are off", and timers drop; back on, a fresh 2–4-day timer); `RaidService.set_next` keeps a horn already sounded (`raid warn` + `raid now` played it twice). Balance: `RaidRules.HOME_EDGE` 2 → 4 (a full fire mate drives off 3–4 footmen, levels 1–5, keeping ~73 % against 3, and loses to 5+ from level 6); a mate out of the game heals at `health_regen` from `"health_at"` (`MateService.keep_health`, `health_now`; older records without the time have not healed), so it is whole by the next raid (before, a hurt mate lost every later raid). Three footmen kill an idle adult in well under a minute (a player must fight). Scenario `raid` (new: horn, the timer's raid, march, an egg broken, one raider killed, the rest home, garrison one short; raid off/on; the castle cleared: no raid from it six days on); `raid_offline` gains a healed-mate step; mp test `_raid` (BotA hears the horn, BotB not; both see the party and the egg go; home). Tests `test_raid_settle`. Wiki `raids.md` (new, generated `raids` table: raiders by level, style and difficulty and whether a full mate holds), `castles.md` (summary), `console.md`, `nests-and-family.md`, `survival.md`, `README.md`; `DECISIONS.md`, `ADDING_CONTENT.md`.

**Phase 20 — Breaking castles and regrowth: tasks done; owner play-test pending.** Design note: the "Phase 20 addendum" in `docs/design/castles.md`. Task 1 (2026-11-18): segment health. `CastleWalls` (damage per segment, server), `CastleStrike` (claw, breath cone and splash tests against segment boxes in the castle's frame; fall damage), `CastleWallService` (`Session.castle_walls`): player claws (`CastleDef.claw_ratio` 0.5), every dragon's breath and shots (`AbilityDef.stone_ratio`: fire 1, frost 0.6, water 0.3, rock spit 2, catapult stone 2, arrow 0) wear segments down; a broken one is rubble (`CastleSite.broken`, read by `CastleGround`, the view and shots); creatures on it drop to the rubble and lose 10 % of full health a metre past 2.5 m (the breaker gets the kill). Shots now stop inside walls and the plinth (a garrison's own shots pass its castle). Console `castle walls`, `castle hit`, `castle break`. Unit test `test_castle_walls`; scenario `castle_break` (fort wall 300: 25 claw strikes or 4 rock spits; fire 20/s; the archer on it falls onto the rubble). Wiki `castles.md` ("Breaking walls"), `console.md`; `ADDING_CONTENT.md`. Task 2 (2026-11-18): wall state sync and saves: the castle state record carries each castle's segment damage (`EntitySync.castle_record`, `PROTOCOL_VERSION` 21; clients work out the rubble with `CastleWallService.set_damage`); `castles.json` format 2 adds `"walls": {index: damage}` (migration `_castles_1_to_2`), loaded at once. Tests: `test_castle_walls`, `test_save_migrations`, scenario `castle_break` (save and load), mp test (BotA sees a broken wall). Wiki `castles.md`. Task 3 (2026-11-18): cleared castles: `CastleGarrison.cleared` set once when its last human dies (catapults and horses do not count); `CastleDef.clear_xp` (fort 200, castle 400) to every player within 600 m and a HUD line; the stable's horses go wild; saved as `"cleared": true` (a cleared record keeps the humans at 0); `garrison empty` clears, `fill` takes it back; console `castle clear`. Tests `test_garrison`, scenario `castle_clear`. Wiki `castles.md` ("Clearing a castle"; dropped a stale "not saved yet" line), `console.md`; `ADDING_CONTENT.md`. Task 4 (2026-11-18): regrowth: a held castle short of people gains ⌈humans left / 4⌉ humans per in-game day (`CastleGarrison.grow`, `groups()`), footmen first, knights last, a horse with each regrown rider while the stable is short, spare horses last, never catapults; `FaunaService` runs it on the world clock once a second (also castles only in the save); progress saved as `"regrow"`; console `castle regrow [days]`, `garrison` shows "regrowing N a day". Tests `test_garrison`, scenario `castle_clear` (regrowth part). Wiki `castles.md` ("Survivors fill it up again"), `console.md`.

**Phase 19 — Knights: tasks done; owner play-test pending.** Design note `docs/design/humans.md` ("Knights" addendum). Task 1 (2026-11-17): knight content: `content/humans/knight.tres` (200 health, `armour` 0.55, `breath_resist` 0.5 — an adult's bite does 11, fire 4.5 per s; morale 0.9; mounted with a `lance`, red tabard and shield); new `HumanDef` looks `plate`, helmet `great`, weapon `lance` (needs `mounted`); meshes for plate, great helm and lance; the big castle's stable 6 → 8 (6 mounted men + 2 spare); the registry checks every garrison role is a human; scenario `human_body` has a knight; wiki `humans.md`, `castles.md`, `console.md`. Task 2 (2026-11-17): `KnightCharge` (ride off to 35 m, wheel, gallop at the dragon, one strike a pass of `charge_damage` 40 × speed / gallop at ≥ 9 m/s, ride on 20 m, wheel and come again; a flyer over the lance is waited under; inside castle walls it thrusts as a rider); shield (`shield_block` 0.5 within `shield_arc` 60° of its facing; `FaunaSim.damage` takes the hit's source); sword on foot (`foot_weapon` 14 per 1.3 s); couched-lance pose and a sword arm mesh; unit test `test_knight`; wiki `humans.md`. Task 3 (2026-11-17): the fort has 1 knight (stable 4 → 5); `HumanDef.regrow_rank` (knights 2, riders 1, men on foot 0; `CastleGarrison.roles()` spawns by it, knights last) and `xp_factor` (knight 1.6: 100 XP); balance `charge_damage` 40 → 30 (scenario `knight`: an adult that dodges every other charge wins at ~70 % health, a juvenile dies to two charges); scenario `knight`; wiki `humans.md`, `castles.md`, `levelling.md` (the wiki table now uses `LevelRules.creature_kill_xp`).

**Phase 18 — Horses: tasks done; owner play-test pending.** Design note `docs/design/horses.md`. Task 1 (2026-11-17): wild horse herds: `content/fauna/horse.tres` (grazer, 350 kg, 140 meat, gallop 15 m/s, herds of 4–9, plains 12 per km², cry `cry_whinny`); new `FaunaDef` fields `neck_rise` and `herd`, body feature `mane`; herd alarm (`Creature.spooked_by` → `CreatureSenses.herd_alarm`: when one sees a dragon the whole herd bolts); kill XP capped at `xp_max_kill` 50 (a horse 50 XP); scenario `horses`; wiki `food-and-hunting.md`. Task 2 (2026-11-17): castle stables: `CastleDef.stable` (castle 6, fort 3) is the garrison role `horse` (saved, synced, spawned last, not counted in morale or a cleared castle); `CastleLayout` stable spots in a courtyard corner away from the gate and catapults and an open shed (posts, roof, hay rack; a look only); `TameBrain`: tame horses graze about the stalls, bolt as a herd to the farthest courtyard spot they can run to straight, never out; console `tpcastle … stable`; scenario `stable`; wiki `humans.md`, `castles.md`. Task 3 (2026-11-17): mounted humans: `Creature.mount_id` links a rider and its horse; `MountRules` (the rider's `HumanBrain` decides, the horse moves with its own brain asleep, a run becomes a 15 m/s gallop that slows closing in; riders fan out; a rider reaches 1.2 m farther and 2 m lower from the saddle); rider dies (or is snatched off) → the horse goes wild and bolts; horse dies → the rider fights on foot; `CreatureState.riding` (28 bytes, `PROTOCOL_VERSION` 20), `BipedPose.riding`; `HumanDef.mount_fauna`; console `rider`; scenario `riders`; mp test checks a rider; wiki `humans.md`, `console.md`. Task 4 (2026-11-17): cavalry in the garrison: `rider` (spear, shield, mail) and `horse_archer` content (`mounted`); stone castle 2 + 2, fort 2 riders (fort `stable` 3 → 4); at spawn a mounted role takes a stable horse while one is left, else comes on foot; a runaway horse (rider dead) leaves the castle's live list and stable count for good and becomes a wild animal of its spawner cell; mounted leash 400 m (`HumanBrain.MOUNTED_LEASH`), a canter home (`MountRules.CANTER`); ridden horses trot at most 4 m/s inside the walls, mounted men route round the keep (`HumanBrain.around`) and turn along stone when blocked; horse archers ride out of the gate before shooting; scenario `cavalry`; wiki `humans.md`, `castles.md`, `console.md`.

**Phase 17 — Archers and catapults: tasks done; owner play-test pending.** Design note `docs/design/siege.md`. Task 1 (2026-11-16): arrows and catapult stones are abilities (`AbilityDef.shooter` `human`/`siege`, `shape` `rock`/`arrow`); `AbilityService.fire_from` shoots one with no dragon owner (hits only dragons, no crater, sent only to peers within 600 m); `lob_pitch` is now exact off flat ground; a shot touching a body hurts it even with no splash; arrow mesh; console `missile`; scenario `missile`. Task 2 (2026-11-17): archers shoot: `ArcherAim` (lead, exact low arc, aim error growing with distance, range 140 m), state `SHOOT` in `HumanBrain` (wall archers stay on their walls and wait out of range; knife up close), a bow draw pose with the bow kept upright; scenario `archers` (3 archers at 40 m hit ~78 %, at 115 m ~5 %). Task 3 (2026-11-17): catapults: `SiegeDef` (`content/siege/catapult.tres`), a creature that never moves; the big `castle` style's two stand in courtyard corners facing out, with two footmen each as crew (`post_of`); `SiegeBrain` throws a stone every ~9 s at a dragon 35–130 m off while a crewman is by it; kill the crew or break it (400 health, bites half); 60 XP; console `siege`; scenario `catapult`. Task 4 (2026-11-17): balance: the aim error also grows with the dragon's speed across the shooter's view (`aim_spread_per_speed`: archer 0.002, catapult 0.006 rad per m/s; `ArcherAim.crossing_speed`), arrow 45 m/s (was 55), `LEAD_PASSES` 4, catapult `lead_share` 0.8; test autopilot `CircleFlight` (`Dragon.autopilot`, console `circle`); scenario `siege` (an adult circles the big castle 90 m out, 25 m up: slow 8 m/s loses 30–105 health in 45 s, sprint 24 m/s 4–12); wiki `humans.md` ("Flying past a castle"), `console.md`.

**Phase 16 — Humans on foot: tasks done; owner play-test pending.** Design note `docs/design/humans.md`. Task 1 (2026-11-16): `HumanDef` content (footman, archer), biped body, `BipedPose`; console `human`, `humans`; scenario `human_body`. Task 2 (2026-11-16): `HumanBrain` (patrol the courtyard, spot a dragon by size, shout the alarm to the castle, chase out by the gate, strike, flee when morale breaks), armour in `FaunaSim.damage`, `CastleGround` (creatures stand on the plinth, walls and the keep block; animals are kept out too) and a stone ramp down from each gate; scenario `human_fight`. Task 3 (2026-11-16): garrisons: `CastleGarrison` counts, `GarrisonService` spawns a castle's humans within 600 m of a player (footmen in the yard, archers on the walls), folds them back past 900 m, 60 live at most; deaths lower the count; console `garrison`; scenario `garrison`. Task 4 (2026-11-16): `castles.json` saves the garrisons that differ from the seed; castle counts are sent to clients within 1.5 km; the multiplayer test has footmen fighting a bot, seen and killed for both. Task 5 (2026-11-16): a human kill gives the mass rule × `xp_human_factor` 1.25 (footman 53 XP, archer 47); scenario `garrison` kills two footmen (meat corpses, XP, count down, still dead after leaving and coming back); wiki page `docs/wiki/humans.md`.

Phases 21 (raids), 20 (breaking castles, regrowth), 19 (knights), 18 (horses), 17 (archers and catapults), 16 (humans), 15 (castles) and 14 (home marker, hunt sense) wait for the owner's play-test. Quick checks per task, the full check at a phase's end (owner, 2026-11-17). Full check at the end of Phase 20 (2026-11-18): 804 unit tests, 84 scenarios, mp test and export all passed (a power cut stopped the run after `dig_return`; the rest was run on its own: 37 min 29 s). Full check at the end of Phase 19 (2026-11-17): 783 unit tests, 83 scenarios, mp test and export all passed (the run was cut off after `time_menu` and the rest was run on its own: ~42 + 10 min). Full check at the end of Phase 18 (2026-11-17): 769 unit tests, 82 scenarios and export passed (50 min 46 s); the mp test failed once on its sound-cue timing check (a growl at BotA not heard within 0.5 s; nothing in Phase 18 touches sounds) and passed when rerun alone. If it fails again, give that check more time. Full check at the end of Phase 17 (2026-11-17): `tools/check.sh` all passed (744 unit tests, 78 scenarios, mp test, export; 47 min 51 s).

## Phase 22 task 5 play-test checklist (owner): humans against dragons

Two machines (or two game windows): `tools/run.sh -- --host --seed=1` plays a dragon; `tools/run.sh -- --connect=127.0.0.1 --body=human` joins as a human (or pick "Play as: Human" on the Join page).

- [ ] The human shoots the dragon with the bow: the dragon's health falls (8 a full draw); 13 arrows kill an adult.
- [ ] The dragon bites, claws and breathes fire at the human: health falls (an adult: 3 blows kill); after the fire it burns on a few seconds.
- [ ] The human raises the shield (Mouse 2) facing the dragon: a bite takes far less.
- [ ] On a horse (`ride horse`, `E`), the dragon's blows mostly hurt the horse; its death throws the rider.
- [ ] The dragon kills the human: the dragon gets XP; the human comes back at a castle gate with its XP (the bar under the health bars).
- [ ] The human kills a deer: XP; `xp` in the console shows the level.
- [ ] On the host, console `setting pvp 0`: the dragon cannot hurt the human, nor the human the dragon.
- [ ] Does a lone archer against a juvenile feel fair, and against an adult hopeless enough? (`balance humans` for the numbers.)

## Phase 22 task 4 play-test checklist (owner): riding

`tools/run.sh -- --seed=1 --body=human --save=human`; you start at a castle gate; console `tpcastle nearest stable` (or walk to the stable shed in a courtyard corner).

- [ ] Walk up to a stable horse: it does not shy from you. `E` gets you on; the HUD shows the horse's health after the weapon line. `garrison` shows one horse fewer.
- [ ] W trots, Shift+W gallops; the horse turns at its own pace (does it feel right, or too slow to steer?); no jumping; stamina does not fall.
- [ ] Ride to the sea: the horse stops at the edge of deep water.
- [ ] X skips the crossbow while riding and the lance on foot. Swing the sword at a deer by the horse's feet (`spawn deer 1 3`).
- [ ] Lance: `npc fire adolescent 60`, hold Mouse 1 and gallop through it: one strike (the lance comes up); at a trot nothing.
- [ ] `E` again: you get off beside the horse; it stays there grazing; `E` gets you back on.
- [ ] `spawn wolf 2 10`: their bites mostly hurt the horse; `ride hurt 1000` at a gallop throws you (you lose about a quarter of your health; the horse lies dead).
- [ ] Quit while riding and Load: back in the saddle.

## Phase 22 task 3 play-test checklist (owner): a human's weapons

`tools/run.sh -- --seed=1 --body=human --save=human`; walk away from the castle; console `spawn deer 1 6`, `spawn wolf 1 10`, `npc fire adolescent 12`.

- [ ] Mouse 1 swings the sword; the deer dies in a few hits; stamina falls; swings come no faster than ~1 a second.
- [ ] Hold Mouse 2: the shield goes up, you walk only; a wolf biting from in front hurts much less.
- [ ] X: spear (a long thrust, reaches farther), bow (hold Mouse 1 to draw, the HUD shows the draw; let go to shoot; a quick tap shoots nothing), crossbow (one shot, "reloading 3 s").
- [ ] Arrows and bolts fly where the screen centre is; do they land near the aiming dot? (The pitch is aimed from the eyes at what the screen centre shows; arrows still drop over distance.)
- [ ] Hit the still dragon with each weapon; walk to the castle and swing at its people: nothing happens to them.

## Phase 22 task 2 play-test checklist (owner): playing a human

`tools/run.sh -- --seed=1 --body=human --save=human` (or the start menu: New game, Play as Human).

- [ ] You start outside a castle gate, facing away from it; the castle's people walk about and leave you alone.
- [ ] Walk, run (stamina falls; at empty you only walk), jump (about knee high), swim in the sea (head out, the dive key goes under); the camera feels right at this size.
- [ ] Hold the eat key in water: the water bar fills.
- [ ] `tp` somewhere: you land on the ground. Walk off a high cliff: you die, and are back at a castle gate in 5 s.
- [ ] Quit and Load: still a human, where you were. Start the same save as a dragon (`-- --save=human`, no `--body`): your dragon is as you left it.

## Phase 21 task 5 play-test checklist (owner): a whole raid

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate`, fly ~200 m away, `nest build`, `young lay` twice, stay near the eggs.

- [ ] `raid warn`: the horn from the fort's way, the HUD line, the red "Raid!" marker; `raid now` a moment later: no second horn, the party comes out of the gate.
- [ ] Fight them as they come (fire, bites): can an adult at level 1 save at least one egg? Killed raiders are one fewer at the fort (`garrison`).
- [ ] `raid off` while a party is out: they turn for home; `raid info` says raids are off; `raid on`: a new raid timed 2–4 days off.
- [ ] Away with a mate (court one first, fly > 1 km off): `raid now`, then `timescale 60` for ~40 s (two in-game days), `timescale 1`, `raid now` again: the mate wins both and is back to full in between.
- [ ] Clear the fort (`castle clear` near it, or kill them all): `raid info` says no castle raids the nest.

## Phase 21 task 4 play-test checklist (owner): raids while you are away

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate`, fly ~200 m away, `nest build`, `young lay` twice, then fly 1 km or more away.

- [ ] `raid now` with no mate: "Raiders from the fort came to your nest while you were away: an egg was lost." Back at the nest one egg is gone; `garrison` at the fort shows nobody missing.
- [ ] With a mate at the nest (court one first), away again, `raid now`: "your mate drove them off but was hurt (1 of 3 raiders fell)"; back home the mate is hurt; the fort is one short.
- [ ] Another `raid now` right after: the hurt mate loses, an egg goes, the mate lives.
- [ ] Is a full mate losing ~3/4 of its health to three footmen too harsh, or should it win easier?

## Phase 21 task 3 play-test checklist (owner): the raid party

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn), fly ~200 m away on open ground, `nest build`, `young lay` twice, stay by the eggs.

- [ ] `raid now`: a party (3 at level 1; `raid info` shows it) comes out of the fort's gate and runs at your nest. Do they find the way (round slopes and water)?
- [ ] At the nest they break the eggs first ("Your egg was broken."), leaving you be while an egg is left; then they come for you.
- [ ] Fly 100 m off: "The raiders turn for home."; they walk back in through the gate and patrol the courtyard; the raid sign on the home marker goes when the last is in.
- [ ] Another `raid now` and fight them: kills give the usual XP; kill two of three: the last turns for home. `garrison` at the fort shows them missing.
- [ ] With a mate at the nest (court one, or a new world): they go for the mate before you.
- [ ] Higher level (`xp 5000` or so): bigger parties, riders on horses and, from the big castle, knights.
- [ ] Too strong, too weak, too slow to arrive (a nest 1.5 km off takes ~4–5 minutes on foot)?

## Phase 21 task 2 play-test checklist (owner): raid warning

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn), fly ~300 m away, `nest spot`, `nest build`.

- [ ] `raid info`: the fort raids your nest; next raid in 2–4 days; the party's size.
- [ ] `raid warn`: a war horn from the fort's direction (turn the camera: it comes from that way), a line "A war horn sounds from the fort to the …", the home marker turns red with a crossed sign and "Raid!". Does the horn sound right (low, distant)?
- [ ] Save, quit and load: `raid info` shows the same next raid.
- [ ] `raid now`: the party marches (task 3); the sign goes when it is over; `raid info` shows the next one 2–4 days on.
- [ ] `castle clear` at the fort: `raid info` says no castle raids it (or the next castle in range does).

## Phase 20 task 4 play-test checklist (owner): regrowth

`tools/run.sh -- --seed=1 --save=regrow`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn).

- [ ] Kill all but two (leave an archer on the wall): `garrison` shows "held, regrowing 1 a day". `castle regrow` (one day): one footman is back in the courtyard. Kill one more so one is left: still 1 a day.
- [ ] Without the console: fly away, play (or fast-forward with the time menu) a day and come back: one more is there. Save and load in between: the progress is kept.
- [ ] `castle regrow 30`: back to full, the knight last, the riders on horses.
- [ ] A cleared castle (`castle clear`): `castle regrow 5` says it is a ruin; nobody comes back.
- [ ] Is a day per 4 survivors the right pace (a fort with 2 left takes ~6 in-game days, 2 hours real)?

## Phase 20 task 3 play-test checklist (owner): clearing a castle

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn).

- [ ] Kill the garrison one by one (or `castle clear` for the rest): while one is alive nothing happens; the last one dead shows "Fort cleared: … a ruin for good. +200 XP" and the stable's horses run off.
- [ ] `garrison` shows `cleared`; fly 1 km away and back: nobody is there. Save and load (with a save name): still empty.
- [ ] Is 200 (fort) / 400 (stone castle) a fair reward next to the kills (~665 for a fort's 12)?

## Phase 20 task 2 play-test checklist (owner): broken walls saved and shared

- [ ] `tools/run.sh -- --seed=1 --save=walls`; `grow adult`, `tpcastle -1_0 yard`, `castle break 3` and claw another piece half down; save and quit (Esc), load: the rubble and the half-worn piece (`castle walls`) are still there.
- [ ] Multiplayer: host and join; the host breaks a wall: the joined player sees the rubble (and can walk through the gap); a player who joins later sees it too.

## Phase 20 task 1 play-test checklist (owner): breaking walls

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle -1_0 yard` (the fort near the spawn), `garrison off` if the garrison gets in the way.

- [ ] Claw a wall piece from the courtyard: `castle walls` shows its health going down; it breaks into a heap of rubble in ~25 strikes and you can walk out through the gap.
- [ ] As an earth dragon (new world, or `ability rock_spit`): about 4 rocks break a fort wall piece; rocks no longer fly through walls.
- [ ] Fire breath on a wall wears it down (20 a second; ~15 s for a fort wall piece).
- [ ] With the garrison on: break a wall piece an archer stands on; it drops onto the rubble and is hurt (or dies, counted as your kill).
- [ ] Land on rubble: you stand on the heap, not in the air where the wall was.

## Phase 19 task 3 play-test checklist (owner): knights in the castles

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, then `tpcastle <id> gate` at the fort near the spawn (1 knight) or the big `castle` 0_-1 (2), and land 60 m out of the gate.

- [ ] The fort's knight rides out with its 2 riders; `garrison` shows `knight 1/1` and 5 horses.
- [ ] An adult beats a knight with real effort: step aside from the charges, bite the horse while it wheels, finish the knight on foot from the side. Each charge you fail to dodge costs ~30.
- [ ] A juvenile (`grow juvenile`) should flee: two charges kill it.
- [ ] Killing a knight gives 100 XP.

## Phase 19 task 2 play-test checklist (owner): knights' charge

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `findbiome plains`, then `rider knight 1 60` (or `tpcastle <id> gate` at the big `castle` 0_-1 and land 60 m outside).

- [ ] The knight rides at you at a gallop, lance couched level and shield up, strikes once as it passes, rides on, turns in a wide circle and comes again. Close up, it first rides off before turning to charge.
- [ ] A late step (or short hop) aside makes it miss.
- [ ] Biting it from the front does about half of a bite from the side or behind (`humans` shows its health).
- [ ] Hover over it out of lance reach: it waits below you instead of charging.
- [ ] Kill its horse: it gets up with a sword and fights on foot.
- [ ] Does the charge feel dangerous but fair (40 a pass, one every 5–6 s)? Balance is task 3.

## Phase 18 task 4 play-test checklist (owner): cavalry

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, then `tpcastle <id> gate` (the fort near the spawn has 2 riders; the big `castle` 0_-1 has 2 riders and 2 horse archers).

- [ ] In the courtyard the riders sit their horses (blue tunics, spears); the stable keeps the rest of the horses (fort 2, castle 2).
- [ ] Land 60 m out of the gate: the riders trot through the gate and gallop at you; horse archers ride out, stop and shoot.
- [ ] Run (or fly low) away across the plain: the riders follow up to ~400 m from the castle, footmen stay near it; farther, they give up and canter home.
- [ ] Kill a rider: the horse runs off wild; `garrison` shows the stable one horse fewer, and it stays so after flying 1 km away and back.
- [ ] Does riding through the gate look all right (they trot inside the walls)? Do they ever get stuck in the courtyard?
- [ ] Known: horses and riders pass through each other and through the stable shed.

## Phase 18 task 3 play-test checklist (owner): riders

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `findbiome plains`, then `rider footman 3 80` (or `rider archer 2 60`).

- [ ] The riders sit their horses: legs down the horse's sides, hands forward, leaning in at the gallop. Does it look right (height in the saddle, where on the back)?
- [ ] They spot you, shout and gallop at you (far faster than men on foot), slow as they close and strike down from the saddle; three come from different sides, not all on one spot.
- [ ] Kill a rider: its horse runs off and lives wild (it flees you like a wild horse). Kill a horse: the rider gets up and fights on foot.
- [ ] Mounted archers stop and shoot from the saddle; up close they use the knife.
- [ ] Multiplayer: a client sees the riders seated.
- [ ] Known: riders and horses pass through each other; castles do not send riders out yet (task 4).

## Phase 18 task 2 play-test checklist (owner): castle stables

`tools/run.sh -- --seed=1 --nosave`; console: `castles`, then `tpcastle <id> gate` (walk in) or `tpcastle <id> stable` (across the courtyard from it).

- [ ] A wooden shed with a hay rack stands in a courtyard corner (not by the gate, not by a catapult), and the castle's horses (stone castle 6, fort 3) graze about it. Does the shed look right next to the walls and the keep?
- [ ] Come in at the gate or land in the courtyard: the horses bolt together to the side of the courtyard away from you and wait there facing away. They never run out of the gate.
- [ ] Kill one (`garrison` shows `horse 2/3`): a big corpse; fly 1 km away and back: still one fewer. The soldiers do not lose heart over a dead horse.
- [ ] Known: the shed is not solid (you and the horses pass through its posts); in the fort the keep hides the far corner, so they run only ~18 m.

## Phase 18 task 1 play-test checklist (owner): wild horses

`tools/run.sh -- --seed=1 --nosave`; console: `findbiome plains`, then look about (or `spawn horse 6` in front of you).

- [ ] Herds of 4–9 horses graze on the plains. Do they look like horses (long legs, raised head on a long neck, black mane and tail)? Next to a deer (`spawn deer`) a horse is clearly bigger.
- [ ] Walk toward a herd: when the nearest one sees you (~60 m) the whole herd bolts together, whinnying when hurt. On foot you cannot catch them (15 m/s); from the air you can.
- [ ] Kill one: a big body (140 food) you cannot lift (350 kg); the XP line says 50 (100 if hunt-sense marked).
- [ ] Too skittish, too fast, too many? Numbers in `content/fauna/horse.tres` (`flee_distance`, `run_speed`, `habitats`).

## Phase 17 task 4 play-test checklist (owner): circling a castle

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle 0_-1 gate` (the big castle, 6 archers, 2 catapults).

- [ ] Fly round it yourself, ~90 m out, slowly: arrows hit now and then, a stone now and then (35). Then at full sprint: most arrows fall behind or wide; you lose little. Weave and it is less still.
- [ ] Hover in front of the wall at 50 m: the archers hit you often (a hovering dragon is easy).
- [ ] `circle 8 90` / `circle 24 90` flies the circle for you (`circle off` to stop); watch your health. Too hard, too easy? Numbers: `aim_spread_per_speed` in `src/humans/human_def.gd` (archer) and `content/siege/catapult.tres`; arrow speed and damage in `content/abilities/arrow.tres`.
- [ ] Wiki: `docs/wiki/humans.md`, "Flying past a castle". Right?

## Phase 17 task 3 play-test checklist (owner): catapults

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles` (the big `castle` style `0_-1` is 1.8 km E), `tpcastle 0_-1 above`, then `siege`.

- [ ] Two catapults stand in the courtyard corners, facing out, each with two footmen behind it. Does the catapult look right (frame, wheels, arm, stop beam)? Do they stand clear of the corner towers?
- [ ] Land 50–120 m outside, in front of one: it turns to you (slowly), the arm is cranked back, then it snaps up and a stone with a deep thump comes over the wall. Stand still: some land on you (~35 health). Keep moving: they miss.
- [ ] Closer than 35 m: it cannot throw at you. Come within ~14 m: the crew fights you.
- [ ] Kill both crewmen (`siege nocrew` for a quick try): it stops. Bite or burn it (400 health; bites do half): it falls apart with a crash, 60 XP; `garrison` shows catapult 1/2, also after leaving and coming back.
- [ ] Known: stones fly through the castle's walls; no wreck lies after breaking it.

## Phase 17 task 2 play-test checklist (owner): archers shoot

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `human archer 3 50` (on open ground) or fly to a castle (`tpcastle above`).

- [ ] The archers stop, turn to you, draw (bow held out upright, string hand to the face) and shoot every 2–3 s. Does the draw look right?
- [ ] Stand still at 40–50 m: most arrows hit (about 4 health each). At 110 m or more: most miss.
- [ ] Fly past fast, or turn after an arrow leaves: it misses behind you. Fly straight and steady: they lead you and hit.
- [ ] At a castle the wall archers stay on the walls: they shoot when you are within ~140 m, and just watch when you are farther. Land next to one: it fights with a knife.
- [ ] Too hard, too easy? Numbers: `aim_spread`, `aim_spread_per_m`, `missile_range` in `content/humans/archer.tres` (the defaults are in `src/humans/human_def.gd`); the arrow's damage and cooldown in `content/abilities/arrow.tres`. Balance comes in task 4.
- [ ] Known: an archer behind a hill shoots into the hill.

## Phase 17 task 1 play-test checklist (owner): arrows and stones

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`.

- [ ] `missile arrow` (40 m in front, 8 m up): an arrow flies at you, pointing along its flight, with a bow's twang; it hits for about 4 health and thuds. `missile arrow 100`: a longer, higher arc; walk or fly sideways and it misses. Does the arrow look right (size, colours)?
- [ ] `missile catapult_stone 70`: a big stone with a deep thump comes down on you: about 35 health, a dust cloud, no crater in the ground.
- [ ] Earth dragon (`ability rock_spit`): rock spit still knocks craters; an NPC earth dragon's spit still finds you (its aim changed a little: exact now on hills).
- [ ] Multiplayer: a client near the server's dragon sees the arrow fly.

## Phase 16 task 5 play-test checklist (owner): killing humans

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle gate`.

- [ ] Kill a footman: it falls on its back and leaves a body you can eat or carry (meat, 25 food). The XP line says "killed a footman" (53 XP; an archer 47). Too much, too little? The number is `xp_human_factor` (1.25) in `content/levelling/default.tres`.
- [ ] Hunt sense (H) lights the humans too; a marked kill pays double.
- [ ] Kill some, fly 1 km away, come back: the dead stay dead.
- [ ] Wiki: read `docs/wiki/humans.md`. Clear, right, anything missing?

## Phase 16 task 3 play-test checklist (owner): garrisons

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, fly to the nearest (the fort 1.5 km SW) or `tpcastle gate`.

- [ ] Within ~600 m the garrison is there: `garrison` says how many are about. The fort: 6 footmen walking the courtyard, 3 archers standing on the walls (they shift a step now and then). The big `castle` style: 10 and 6.
- [ ] Land near: the footmen shout and come out by the gate. Archers stay on their walls (their bows come in Phase 17).
- [ ] Kill some, fly 1 km away and come back: the dead stay dead (`garrison`: e.g. footman 4/6); the hurt come back whole. Kill most: the rest run when they see you.
- [ ] `garrison empty` / `garrison fill`: the castle empties or fills up again.
- [ ] Saved (task 4): kill a few, save and quit (`tools/run.sh -- --seed=1 --save=humans`), load: `garrison` shows the same count. Multiplayer: a client's `garrison` near the castle shows the server's count; a footman one player kills is gone for the other.
- [ ] Frame rate near a castle with its garrison about (`perf`: the `garrisons` and `fauna_step` lines stay small).

## Phase 16 task 2 play-test checklist (owner): humans fight

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle gate`, then `human footman 4 25` (they spawn by the castle and belong to it). Or `tpcastle yard` and `human footman 4 12`.

- [ ] Stand still: one footman stops, faces you and shouts (a grunt), the others come running; they surround you and swing; your health drops (6 a swing less a little for scale, every 1.2 s each).
- [ ] Bite or claw them: mail takes a fifth of each hit. Kill three: the last one runs off (out of the gate if inside).
- [ ] Walk away 130 m from where they were spawned: they stop chasing and go back to walking about.
- [ ] Inside the walls they walk about the courtyard and never through a wall, tower or the keep; to reach you outside they go out by the gate and down the new **stone ramp**. Does the ramp look right? Do they float or sink anywhere?
- [ ] Hover or fly over 60 m above them: they gather and watch, not chase.
- [ ] As a hatchling (`grow hatchling`), they notice you only within ~30 m.
- [ ] Wolves and deer no longer walk through castle walls.

## Player wiki (2026-11-16)

Owner request: a player wiki, Markdown in the repo: `docs/wiki/` (start at `docs/wiki/README.md`). 16 pages; data tables generated from `content/` by `tools/wiki.sh` (test `test_wiki` keeps them current). For the owner: read it through and say what is wrong, unclear or missing.

## Play-test feedback

Owner play-tests are logged in `docs/PLAYTEST.md` (open items first). 2026-11-15: rocking an egg takes a second off each rock; hatchlings fly (flapping ×3 stamina), juveniles tire faster (×2); a young dragon's paws and jaw shrink with it; flight, landing and pause items — all done. Last open item (caves) done 2026-11-16: no hum or drips; every effect echoes in a cave, and the world outside fades out deep in.

## Castles, humans and horses: planned (2026-11-16)

Owner request: castles with foot soldiers, archers, catapults and knights; wild and tame horses; raids on a nest near a castle every few days (more humans at a higher level) until the castle is cleared; survivors repopulate; later, play as a human. Planned as Phases 15–22 in `docs/ROADMAP.md`; umbrella design note `docs/design/castles.md`; decisions in `docs/DECISIONS.md` ("Castles, humans and horses — plan"). Nothing built yet.

## Phase 27 play-test checklist (owner): farm store and broken farms

`tools/run.sh -- --seed=1`, `tpfarm nearest gate` (the fort's farm `-1_0/0`); `grow adult`; `store`, `farm walls`.

- [ ] `store` shows what the farmers brought in (harvests, milk, eggs, wool); it fills over a day or two (`field grow 24`).
- [ ] As a fire dragon, burn the barn down (about 10 s of breath): it falls into a low charred heap you can walk through; nearby fences may burn too.
- [ ] As a frost or water dragon, break another building or fence piece (slower); claws work too, bites do not.
- [ ] Stand in the burnt barn and eat (F): meat and eggs first, then milk, grain and vegetables; the wool stays; `store` goes down.
- [ ] As a hatchling or juvenile, eat at the barn door without breaking it; as an adult you cannot.
- [ ] Break a pen's fence: its animals bolt; break the house: the farmers run off over the fields instead of hiding.
- [ ] Save, quit, load (and in multiplayer, on the other player's screen): the heaps and the emptied store are the same.

## Phase 26 play-test checklist (owner): crops and farmers

Start with `tools/run.sh -- --seed=1` and `tpfarm nearest gate` (the fort's farm `-1_0/0`), or any farm (`farms`).
- [ ] The fields show their stages: bare furrows, dark seed rows, shoots, green crops, ripe golden wheat/barley, cabbages, carrot and turnip tops; stubble after harvest.
- [ ] By day 3–4 farmers (straw hats, pitchforks) come out of the house; watch one plough, sow, fetch water at the well and water, harvest and carry to the barn (`fields`, `farmers`, `barn` show what is going on; speed time with the fast-forward buttons).
- [ ] They milk the cows, shear the sheep and gather eggs (`farm produce` drops, `barn` fills).
- [ ] Fly in close as an adult: the farmers run into the house and stay in a while; as a hatchling they poke at you.
- [ ] At 20:00 they go in; at 6:00 they come out.
- [ ] Land on a ripe wheat field and eat (F): food goes up, the field turns to stubble.
- [ ] Leave for a day (or `field grow 24`) and come back: the fields moved on.
- [ ] The frame rate holds near a farm.

## Phase 25 play-test checklist (owner): farm animals

`tools/run.sh -- --seed=1`; console `tpfarm` (the fort's farm `-1_0/0`: 3 cows, 4 pigs, 10 chickens), `farm animals`; a dairy for sheep and goats (`farms`, then `tpfarm <id>`).

- [ ] The animals look right: cow (patches, udder, horns), pig (snout, curly tail), sheep (fleece, dark face), goat, chickens (comb, wings that flap when they run).
- [ ] They graze in their pens and never walk through a fence; land by a pen: they crowd to its far side; by the coop the chickens scatter.
- [ ] As an adult, swoop on the farm and carry off a cow (`grow adult`); eat it (beef).
- [ ] Fly 2 km away and back: the cow you took (and any you killed) is still missing; save, quit, load: still missing.
- [ ] `farm fence break <pen>`: that pen's animals run off and live as wild animals.
- [ ] The frame rate holds at a farm with its animals.

## Phase 24 play-test checklist (owner): roads

`tools/run.sh -- --seed=1`; console `roads`, `tproad` (the fort `-1_0`'s farm road), `tproad -1_1|-2_2` (a 2.6 km castle road).

- [ ] Follow a road from a castle's gate to its farm and on toward the next castle: it looks like a road (gravel between castles, earth to farms), lies on the ground, never climbs a cliff or runs into a lake.
- [ ] No trees or bushes on a road; dig a hole in one (it is gone there).
- [ ] `road walk footman` (and `road walk footman run`) near a road: the footman keeps to it, stops at the far end and stays round there; come close and it fights, then walks on.
- [ ] The frame rate holds flying along roads.

## Phase 23 play-test checklist (owner): farms

`tools/run.sh -- --seed=1`; console `farms`, then `tpfarm` (the nearest, `-1_0/0`, 1.7 km SW of the start).

- [ ] The farm sits well on its hill: the terrace wall meets the ground all round, the ramp runs down from the gate to the ground, nothing floats or sinks.
- [ ] Fly round it: house, barn, well, fences and pens look right from every side (no missing or inside-out faces); the fields follow the slope and look ploughed.
- [ ] Land in the yard, on the barn's roof (`tpfarm barn`) and on a field (`tpfarm field`): you stand on them; you cannot walk through fences or buildings.
- [ ] No trees or bushes on the yard, ramp or fields; the forest comes up to the fields.
- [ ] Look from the fort (`tpcastle -1_0 tower`): the farm is in reach, its gate faces the fort.
- [ ] Visit a dairy and a grain farm (`farms`, then `tpfarm <id>`): different pens and many more fields.
- [ ] The frame rate holds flying over farms.

## Farms, roads and the economy: planned (2026-11-19)

Owner request: farms near castles (close enough for the castle to fight for them), roads between castles and farms that people travel, farm animals (cows milked, chickens lay eggs, pigs, sheep, goats) and crops a dragon can eat, farmers ploughing, planting, watering and harvesting, and a store per farm as the seed of a human economy; the end goal is a human player building castles, farms and barracks to raise soldiers. Owner choices: farms regrow a castle's garrison (a castle is a ruin only when it and all its farms are empty); every elemental attack damages every building; a dragon eats animals and crops and raids the store; the economy (coin, trade, building, barracks) is an outline in the ROADMAP backlog for now. Planned as Phases 23–28 in `docs/ROADMAP.md`; umbrella note `docs/design/farms.md`; decisions in `docs/DECISIONS.md` ("Farms, roads and the human economy — plan"). Nothing built yet.

## Next task

1. Apply any new owner play-test feedback first, one task per item (`docs/PLAYTEST.md`).
2. Otherwise Phase 28 task 4 (console, scenarios `farm_defence` and `castle_refill`, mp, balance, wiki), then the full check.
3. Road follow-ups (backlog): road speed for the human player (client-predicted movement), bridges.
3. Phase 22 follow-ups still open (unscheduled): wild dragons that hunt human players, slow/push breath on a human, horse stamina, human upgrades, human-vs-human fights.

## Phase 15 play-test checklist (owner): castles

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles` (the nearest is a fort 1.5 km SW), `tpcastle above` (or fly there).

- [ ] Fly to a castle: it can be seen from far (about 1.8 km at view distance 1), sits well on the ground on its stone base, no trees grow through it. Does it look like a castle? Too plain, too grey, wrong size against your dragon?
- [ ] Land on a wall, a tower and the keep's roof; walk along a wall; walk in through the gate (`tpcastle gate`) and about the courtyard (`tpcastle yard`). You never fall through or get stuck.
- [ ] The frame rate holds near a castle and flying over several (`perf`: the `castles` line stays small).
- [ ] `castle info` and `tpcastle <id> wall|tower|gate|above` work for another castle from the list (the big `castle` style is `0_-1`, 1.8 km E).
- [ ] Multiplayer: another player sees the same castles and can land on them.
- [ ] Known, not yet handled: digging aimed at a wall digs the ground behind it. (Animals are kept out of castles since Phase 16 task 2.)

## Wing streaks and drift play-test checklist (owner, 2026-11-16)

Owner request: streaks off the wings flying fast or turning tight; a little drift in turns; adjustable; not an upgrade. `tools/run.sh -- --seed=1 --nosave`; console: `grow adult`. Climb high, glide, hold A or D; dive or stoop.

- [ ] A hard bank (A or D held) at glide speed: thin white streaks from both wing tips; a gentle glide shows none. In the bank the dragon slides a little wide of the turn (about 34°), and lines up again when you let go.
- [ ] A dive or stoop: streaks from about 32 m/s, full from about 54 m/s.
- [ ] Too much drift or too little? Console `drift 2` doubles it, `drift 0` turns it off, `drift` shows it. Owner play-test: `drift 3` felt best, now the default. The kept number is `air_drift` (0.45 s) in `src/dragon/dragon_def.gd`.
- [ ] Streaks too strong, too long, too early? Console `streaks 0.5` (strength), `streaks speed 1.8 3` (× glide speed), `streaks turn 1.0 1.5` (g), `streaks length 0.45` (s); `streaks` shows them. Tell me the numbers to keep (`src/dragon/streak_rules.gd`).
- [ ] Multiplayer: another player's streaks show.

## Blood spatter play-test checklist (owner, 2026-11-16)

Owner request: red pixels scatter from whatever takes damage. `tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `wild go` (or hunt a deer).

- [ ] Bite or claw an animal or a wild dragon: a spray of small red drops flies off it and falls. Hit harder (or a bigger body): more drops.
- [ ] Get hit by the wild dragon: you bleed too. Breath on a body: a steady trickle, not a fountain.
- [ ] Starving or a hard landing costs health without blood.
- [ ] Too big, too small, too many, too dark? Numbers: `PIXEL` (0.14 m) and `LIFETIME` in `src/combat/blood_spatter.gd`; piece count in `src/combat/blood_rules.gd`.
- [ ] Multiplayer: a client sees the blood of hits near it.

Also found 2026-11-16 (not changed yet, owner to choose): a wild earth adult kills a plain fire adult in ~5 s; a rock spit already in the air lands together with its first bite (30 + 45 in 0.02 s), which reads as a one-hit kill.

## Zoom climb play-test checklist (owner, 2026-11-16): passed

Owner play-tested 2026-11-16: "working great".

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`. Climb high with Space, then dive (look down with W, or stoop with middle mouse), then look up with W held.

- [x] Pulling up out of a fast dive keeps speed for a good while and wins back much of the height (unit test: a stoop from 75 m/s regains ~84 m, was ~55 m; ~45 m/s two seconds into the climb, was ~32).
- [ ] It still slows down and stalls if you hold the nose up; dive-and-climb never gains height overall.
- [ ] Upgrades (U) → Sleek Wings: each rank −12 % zoom drag (rank 5: ~97 m regained). Worth a point?
- [ ] Too much, too little? The number is `zoom_drag` (0.3) in `src/dragon/dragon_def.gd`; per rank `zoom` in `content/upgrades/sleek_wings.tres`.

## Phase 14 play-test checklist (owner): home marker and hunt sense

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `nest spot`, hold N to build.

- [ ] Fly 200 m or more from your nest: a small pale diamond sits on the nest with the distance under it. Turn away: it moves to the screen's edge as a small arrow pointing the way (at the bottom when the nest is behind you). Within 30 m it fades out. Subtle enough? Easy enough to follow?
- [ ] As a hatchling or juvenile with no nest of your own, the marker shows the species' nest (your mother's).
- [ ] Options → General → Home marker: Off hides it.
- [ ] Press H: for 6 s the animals within 70 m turn amber and can be seen through hills and trees, each with a small chevron over it; wild dragons turn red. Your mate, young and mother do not. "Hunting" and a bar under the XP bar; then "Hunt sense in 20 s". A press in that time says your senses need rest.
- [ ] Upgrades (U) → Keen senses: each rank +20 % time and reach (rank 5: 12 s, 140 m).
- [ ] Kill an animal that glowed (within 2 minutes after the sense): the XP line says "hunted a …" and gives twice the XP of a plain kill.
- [ ] Too bright, too dim, too long, too short, rest too long? Say which number.

## Phase 13 play-test checklist, part 7 (owner): release builds

Build with `tools/export.sh` (once before: `tools/setup.sh --templates`, 1.3 GB). The folders and archives are in `build/0.13.0/`.

- [ ] Linux: unpack `DragonLife-0.13.0-linux-x86_64.tar.gz` somewhere outside the project, run `./DragonLife.x86_64`: the start menu, a new game, sound and music, saving and loading.
- [ ] Windows: copy `DragonLife-0.13.0-windows-x86_64.zip` to a Windows PC, unpack, run `DragonLife.exe` (Windows may warn about an unknown publisher: "More info" → "Run anyway"). Same checks.
- [ ] Host on Windows (New game, Players: "Host: others may join"), join from Linux (Join a game, the PC's address; UDP 24555 open in Windows' firewall). See each other, fight, dig.
- [ ] Dedicated server from the release folder: `./server.sh --seed=5` (or `server.bat --seed=5` on Windows); join it; `players` lists you; `quit` + Enter saves and stops; start it again and the world is the same.
- [ ] The README in each folder: clear enough for someone who has never seen the game?

## Phase 13 play-test checklist, part 6 (owner): balance

`balance` in the console prints the numbers of one life (`balance mother`, `balance levels`, … and a species).

- [ ] A new life (`tools/run.sh -- --seed=1 --nosave`, from the egg): the mother's first meal comes soon after hatching; later she flies out only when you are getting hungry (about every 7 minutes as a hatchling), and you never run out of food in the nest while she is about.
- [ ] Level 2 comes some 20 minutes after hatching ("grew into a …" also gives XP at each stage).
- [ ] As a juvenile, a wild adult is clearly too strong (flee); as an adult, a wild adolescent is beaten.
- [ ] Anything that feels too slow, too fast, too much or too little: say which number (the table names them).

## Phase 13 play-test checklist, part 5 (owner): performance

Play normally (`tools/run.sh -- --seed=1 --start=juvenile`); `perf` in the console shows where the time went since `perf reset` (ms per second of 1000), plus fps and draw calls.

- [ ] The game feels smooth at the nest with the mother and animals about, and in fast flight (a hitch now and then while flying fast over new land is the terrain arriving).
- [ ] Animals near you move as smoothly as before (they now think and step 10 times a second instead of 20; they are drawn in between). Deer fleeing, wolves chasing: no stutter, no sliding through slopes?
- [ ] The game starts a little faster (sounds are baked side by side: ~0.8 s instead of ~1 s).

## Phase 13 play-test checklist, part 4 (owner): music

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `music` in the console says what the music is doing; `music play` begins a piece now, `music stop` ends it, `music mood day|night|danger|auto` forces a mood.

- [ ] The game starts quiet; after ~8 s a slow piece: a low drone, soft pad chords and a plucked tune. Pleasant, or does it grate? Too loud against the effects?
- [ ] A piece lasts 1–2 minutes, then quiet for 1–2½ minutes. Too often, too rare?
- [ ] `time 0`: night music, slower, a bell instead of the pluck, in a minor key.
- [ ] `hurt 20` (or get near a wild dragon, `wild`, until it growls): the danger music starts at once, faster with a low pulse; it ends ~8 s after the danger passes (12 s after the last hurt or growl). Low health (`setvital health 15`) keeps it going.
- [ ] Options → Sound: the Music slider changes the music (and nothing else); 0 mutes it.

## Phase 13 play-test checklist, part 3 (owner): ambience

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `ambience` in the console says what is heard where you are; `ambience <id>` plays a call 12 m away; `ambience busy 5` makes wildlife call five times as often.

- [ ] Stand in a forest by day: a soft wind, birds now and then from round about (warbles, chirps, a crow). Too often, too loud, too samey?
- [ ] `time 0`: crickets and an owl instead. Dawn and dusk mix both. Swamp at night: frogs. Desert by day: cicadas. Snow and volcanoes: nearly only wind.
- [ ] Fly fast and high: the wind rises and rushes higher; it settles when you land. Does it grate on long flights?
- [ ] Walk to the shore and swim: the surf grows as you near the sea or a lake, gone well inland or high above.
- [ ] Dig into a hillside or find a cave: wind, surf and birds fade; your steps, wings and bites echo (changed 2026-11-16: no hum or drips); deep in, nothing from outside is heard (a deer or another dragon out on the surface), but an animal or dragon in the cave with you is.
- [ ] Options → Sound: Effects changes the ambience too.

## Phase 13 play-test checklist, part 2 (owner): the world's sounds

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `sound` lists every sound; `sound <id>` plays one at the dragon.

- [ ] Bite or claw an animal: a thud and its cry (a deer bleats, a boar grunts, a wolf yelps, a rabbit squeaks); killed, a last, lower cry. Too often, too loud?
- [ ] Breathe (Q held, fire/ice/water dragons): a roar, a hiss, a gush, steady while held? Rock spit (earth): a thump when it leaves, a crash where it lands.
- [ ] Get near a wild dragon (`wild`): it growls while it warns. Hit by it, or hit another dragon: a thud, and (others') grunts.
- [ ] As a hatchling (`--start=hatchling`): the mother calls when she puts food in the nest.
- [ ] `young cold` at your nest with an egg: a falling three-note warning. `xp add` to a new level: a rising chime. Building a nest: a rustle and two notes.
- [ ] Menus: every button clicks (quietly). Options → Sound: Effects changes all of these.
- [ ] Host + join: the other player hears your fights and growls near them, not from far away.

## Phase 13 play-test checklist, part 1 (owner): the dragon's sounds

Start a game with the sound on (`tools/run.sh -- --seed=1 --start=adult`, or New game). `sound` in the console lists the sounds; `sound <id>` plays one at the dragon.

- [ ] Walk and run: footfalls in step with the feet, louder running? Too loud, too quiet, too samey?
- [ ] Take off and flap: one whoosh per down-stroke; gliding silent? Dive and land: a thud (and a grunt if it hurt)?
- [ ] Into water: a splash, then paddling strokes while swimming.
- [ ] Dig (E), eat or drink (F), bite, claw, display (R): crunch, chomp, snap, swipe, a call. Do any grate after a minute?
- [ ] `hurt 20`: a grunt; `kill`: a groan. As an egg (`--start=egg`), rocking knocks.
- [ ] A hatchling (`grow`/`age`) sounds higher than an adult; another player's dragon (host + join) is heard too.
- [ ] Options → Sound: the Effects slider changes all of these; Master mutes them.

## Phase 12 play-test checklist, part 5 (owner): keys and the whole way

Screenshot: `out/menu_flow_controls.png` (`tools/screenshot.sh menu_flow`; also `game`, `loaded`). The keys are kept in `options.cfg`, section `[keys]` (only the changed ones).

- [ ] The whole way: `tools/run.sh` → New game → play a little → Esc → Main menu → Load game → Play: the same dragon where you left it → Esc → Main menu → Load game → Delete → it is gone.
- [ ] Options → Controls: click Dig, press G: Dig shows G. Click Eat and press G: Eat gets G and Dig gets Eat's old F (the line under says so). Esc while it says "Press a key…" cancels (and does not close Options).
- [ ] Rebind *Take off / flap* to a mouse button or another key and Apply: does the dragon take off with it, and does the free camera (F3) rise with it?
- [ ] After Apply the keys work in the game at once and stay after quitting; Back without Apply keeps the old ones; *Reset to defaults* + Apply brings back W A S D etc.
- [ ] Do the upgrade screen's "U or Esc to close" and the level-up line show your key for Upgrades?
- [ ] Is anything missing from the list you would like to rebind? Are the names clear?

## Phase 12 play-test checklist, part 4 (owner): options

Screenshots: `out/options_{start,pause}.png` (`tools/screenshot.sh options`). The options are kept in `~/.local/share/godot/app_userdata/DragonLife/options.cfg`.

- [ ] Start menu → Options: change things, Back: nothing changed (open it again). Change them and Apply: they stay after quitting and starting again.
- [ ] Window: Fullscreen, Borderless and back to Windowed; a window size. Does the window do the right thing on your screen?
- [ ] Vsync off: does the game feel smoother or show tearing? (There is no frame-rate display yet.)
- [ ] View distance 50 % and 150 %, quality Low and High in a game (Esc → Options → Apply): does the land in the distance and the frame rate change as you would expect? Is High worth it on your machine?
- [ ] Your name: New game and Join start with it.
- [ ] Autosave Off: no "Saved" line any more; 5 minutes: one every 5 minutes. (There is no sound yet, so the volume sliders do nothing you can hear.)

## Phase 12 play-test checklist, part 3 (owner): the pause menu

Screenshots: `out/pause_menu_{open,hosted}.png` (`tools/screenshot.sh pause_menu`).

- [ ] In a game, Esc opens the menu; the game is paused (the time menu at the top right says Paused); Esc or Resume closes it and you steer again. Esc still closes the upgrade screen (U) and the console first.
- [ ] Save: the line under the buttons says "Saved just now"; reopened a few minutes later it says how long ago.
- [ ] Every minute a quiet "Saved" shows at the bottom right for a moment. Is it too much, or easy to miss?
- [ ] Main menu brings you to the start menu; Load the world: you are where you left. Quit game closes the game; loading it again you are where you left.
- [ ] Hosting (or joined to a friend): the menu says the game runs on, and your dragon stands still while it is open. A joined player has *Leave game* and a greyed *Save*.

## Phase 12 play-test checklist, part 2 (owner): host and join from the menu

Two machines on one network if you can (or two windows on one: `tools/run.sh` twice). Screenshots: `out/menu_join_{connecting,unreachable,host,server_gone}.png` (`tools/screenshot.sh menu_join`).

- [ ] New game with Players "Host: others may join" (port empty = 24555; allow UDP 24555 through a firewall). On the other machine: Join a game, the host's address, a name and a dragon; Join shows "Joining …" and then you are in the host's world.
- [ ] Load game with Host chosen above the list: the friend can join your saved world.
- [ ] Join an address where nothing runs: after about 10 s you are back at the menu with "Could not reach …"; Cancel on the Joining page goes back at once.
- [ ] While joined, the host quits (closes the window): the joined player is back at the menu with "The server closed the connection".
- [ ] A dedicated server (`tools/server.sh`), type `quit` + Enter: it saves and ends at once (it used to wait for another Enter); joined players come back to the menu.

## Phase 12 play-test checklist, part 1 (owner): the start menu

`tools/run.sh` (no arguments) now opens the start menu; anything on the command line (`-- --start=adult`, `--host`, `--save=…`) still starts at once. Screenshots: `out/start_menu_{main,new_game,load}.png` (`tools/screenshot.sh start_menu`).

- [ ] New game: give a world name, a seed (try a word: the same word gives the same world), your name, a dragon, Egg or Adult, Survival or Creative, a difficulty; Start. Are you that dragon in that world (`difficulty` in the console)?
- [ ] Quit (close the window), run `tools/run.sh` again, Load game: your world is listed (dragon, age, when saved); Play brings you back as the same dragon where you left.
- [ ] Delete a save: it asks first, then it is gone from the list (and from `~/.local/share/godot/app_userdata/DragonLife/saves`).
- [ ] Is the menu readable and in the right place at your window size?

## Phase 11 play-test checklist, part 4 (owner): a levelled line and balance

`tools/run.sh -- --start=adult` and play a while; or see `tools/run_scenario.sh bloodline` and the multiplayer test.

- [ ] Hunting now gives twice the XP it did (a deer 40, a rabbit about 1): a dragon that hunts should be about level 5 when grown (day 9), a quiet one level 3. Does a grown dragon reach level 10 at a fair pace (~4 hours of play)?
- [ ] `xp set 1700`, buy something with U, have a young (Phase 10 part 6), then `kill`: you live on as the young with a quarter of the XP (`xp` says 425) and no upgrades: spend the points again.
- [ ] With a friend (`--host` / `--connect`): the client's XP bar moves, a level line appears, and U buys on the client (health bar grows).

## Phase 11 play-test checklist, part 3 (owner): the upgrade screen

`tools/run.sh -- --start=adult`, console `xp set 1700` (level 10, 9 points). Screenshots: `out/upgrade_screen_{level1,open,spent}.png` (`tools/screenshot.sh upgrade_screen`).

- [ ] **U** opens the panel in the middle; the mouse is free, the game runs on; U or Esc closes it and the mouse is caught again.
- [ ] Each row: name, description, rank pips, cost, "now → next" (e.g. "Health 110 → 120"); Buy works and the pips, points and numbers change at once.
- [ ] With no points every Buy is greyed (hover: why). Readable? Too big or small on your screen?
- [ ] Reaching a level says "press U to spend it".

## Phase 11 play-test checklist, part 2 (owner): upgrades

`tools/run.sh -- --start=adult`, then in the console: `xp set 1700` (level 10, 9 points), `upgrade` (list), `upgrade <id>` to buy a rank (or use the screen, part 3), `upgrade reset` to take them all back, `dragon` to see the numbers.

- [ ] `upgrade tough_hide`: the health bar's maximum grows 10 % a rank and the bar keeps its share.
- [ ] `upgrade strong_claws` a few times, then bite a deer or `npc earth adult 4.5`: animals die in fewer bites.
- [ ] `upgrade digger` to rank 5: digging feels faster? (+15 % a rank.)
- [ ] `upgrade inner_fire`: the breath burns harder. `upgrade lean_body`: food and water last longer.
- [ ] `upgrade endurance`: longer flights before you run out of stamina.
- [ ] Buying without points, or past rank 5, says why. Quit and load: the ranks are kept. A new egg (`egg`) has none.
- [ ] Are the per-rank amounts worth a point each? Any upgrade you'd never buy?

## Phase 11 play-test checklist, part 1 (owner): experience

`tools/run.sh -- --start=adult` (or a new game from the egg to see day XP from the start). Console: `xp`, `xp add <n>`, `xp set <n>`, `setting xp_gain <ratio>`.

- [ ] A thin green bar with "Level 1" sits under the vitals bars (none while an egg).
- [ ] Eating fills it a little (0.25 XP per food point); a kill gives a step (a deer 40 XP, a rabbit about 1; 20 before task 4's tuning); `xp` shows the numbers.
- [ ] Each new in-game day of age gives 20 XP (a day is 20 real minutes; the time menu's x8 speeds it up).
- [ ] Reaching a level shows "Level n! You have 1 new upgrade point." at the top left (nothing to spend it on until task 2).
- [ ] Does the pace feel right: about level 5 when grown up (day 9)? Too fast or slow?
- [ ] Quit and load: the level is kept. Die with no young: back to level 1. Live on as your young: a quarter of the XP is kept.

## Phase 10 play-test checklist, part 7 (owner): pairs of players and a family

Two games on one machine: `tools/run.sh -- --host --start=adult --dragon=fire` and `tools/run.sh -- --connect=127.0.0.1 --start=adult --dragon=fire` (give each a name with `--name=…` if they would share one). The console works on the host only: `nest spot`, `nest build`, `nest pair <player>`, `nest leave`, `young …`, `bloodline`, `kill`, `teleport`/`tp` to bring the two together. Single player: `tools/run_scenario.sh family`.

- [ ] Host builds a nest; the client walks within 10 m of the host near it. Host displays (R): the client's HUD says "Host displays to you. Display back (R) to pair with it." The client displays within 8 s: both are told "You and … are a pair! The nest is yours together." The tap report at the nest says "You share it with …" for each.
- [ ] Either of you holds the nest key at the nest to lay; the egg stays warm while either of you is within 4 m, and goes cold when both are away. You cannot hurt each other (even with PvP on), nor the eggs.
- [ ] When an egg hatches both are told; the hatchling eats what either of you brings (fire: lizard meat). A juvenile follows whichever of you is nearer.
- [ ] One of you dies with a young one in the nest: it lives on as the oldest ("… still keeps the nest: it must feed you."). The other must feed it.
- [ ] One of you dies with no young: "Your nest stays with …"; the nest is the other's alone.
- [ ] Single player, with a mate: live on as your hatchling (`kill`), then `grow adult`: "You are grown: your parent leaves the nest. It is yours now; court a mate of your own." Is that the right end for the mate?
- [ ] Balance (`tools/test.sh -gselect=test_family_balance.gd` prints the table): an egg left alone in a full fire nest keeps warm about 75 real seconds, in a poor one 25; a parent warms it to full in about 12 real seconds. A hatchling wants about 2 pieces of meat a game day (20 real minutes), a juvenile 3. Raising a hatchling until it leaves takes about 100 real minutes. Do these feel right?
- [ ] The whole phase: build a valid nest, court, raise a hatchling, die and continue as it.

## Phase 10 play-test checklist, part 6 (owner): bloodline

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try quitting while dead). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate settle`, `young lay`, `young age <days> [id]`, `bloodline` (your generation and who you would live on as), `kill`. Scenario: `tools/run_scenario.sh bloodline`.

- [ ] With a hatchling (or an egg) in your nest, `kill` (or die any way): after the countdown you are the oldest of them, where it was, with its age, health and hunger. The HUD: "You live on as your young hatchling: generation 2." and "Your mate still guards the nest and feeds you." The hatchling you were is gone; the other eggs and young stay.
- [ ] As a young one in your nest: the mate brings food for you too, and sits on the eggs (you do not warm them); the species' mother does not come. Juvenile brothers and sisters do not follow you.
- [ ] Die with no young: "You left no young. You start again as …", "Your line ended after N generations.", "Your nest is given up." The nest is gone and the mate with it.
- [ ] Die, quit before the countdown ends, load again: you start as your young (or, with none, as a new life and without the nest), and `bloodline` shows the generation kept across the reload.
- [ ] Does living on feel right? Should the line end some other way (e.g. keep the nest for a new egg)?

## Phase 10 play-test checklist, part 5 (owner): eggs and young

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try reloading; also `ice`, `earth`, `water`). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate settle`, then `young` (your eggs and young), `young age <days>` (0.1 hatches, 2 a juvenile, 5 grown), `young hungry`, `young cold`, `young lay`, `mate fetch`. Pictures: `tools/screenshot.sh brood` → `out/brood_eggs.png`, `out/brood_hatchling.png`.

- [ ] Without a mate, holding N at your nest says you need one. With a mate, holding N in the nest lays an egg ("You lay an egg (1 of 2 in this clutch)") and costs a quarter of your food; a second egg the same day; a third is refused ("Your next clutch is due on day …"). Tapping N at the nest lists the eggs.
- [ ] Your claws, teeth and breath do not hurt your eggs; a fire breath on a fire egg warms it.
- [ ] Walk away from the nest: the mate goes and stands on the eggs. Send it for food (`mate fetch`) and stay away: after a while "Your egg is getting cold!", and later "Your egg went cold and died." (an ice egg keeps about three times as long as a fire egg). Come back in time and it warms again.
- [ ] An egg hatches about two minutes after it was laid ("An egg hatched!…"). The hatchling stays in the nest, wanders a little, and when hungry eats the meat your mate brings; it leaves other food alone. Kill its prey (lizard for fire) and drop it in the nest: it eats that too. Unfed for long it starves.
- [ ] As a juvenile (`young age 2`) it follows you about within 60 m, flying when you fly, and goes home when you leave it behind.
- [ ] Quit and load again: the eggs and young are back with their age. Fly over 900 m away and back: they are there again (nothing happened to them meanwhile).
- [ ] While the nest holds eggs or young, building a nest elsewhere is refused.
- [ ] Grown (`young age 5`) it leaves: "Your young fire dragon is grown and leaves the nest (1 raised)", and flies off. The nest report counts it.

## Phase 10 play-test checklist, part 4 (owner): the mate

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try reloading; also `earth`, `water`, `ice`). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate` (what your mate is doing), `mate settle` (the follower settles now), `mate fetch` (it fetches food now), `npc earth` (a still stranger). Picture: `tools/screenshot.sh mate` → `out/mate_guard.png`.

- [ ] Win a wild dragon (task 3), fly home: when it comes within 20 m of your nest it settles: "Your mate settles at your nest and guards it." It walks to a spot beside the nest and stands guard, looking about. The nest report (tap N at the nest) ends with "Your mate guards it."
- [ ] It drives off animals near the nest and fights any other dragon that comes within 25 m (also a friend's), and one that strikes it. It never minds you, and your claws and teeth do nothing to it.
- [ ] `mate fetch`: it flies out of sight and comes back with food, which it lays in the nest. (It feeds young from task 5 on; until then it only fetches when asked.)
- [ ] Wild dragons of your species take no notice of your displays: "You have a mate already."
- [ ] Quit and load again: the mate is back at the nest with the health it had. Fly over 900 m away and back: it is there again.
- [ ] Build a new nest: the mate goes to it.
- [ ] Let it be killed (`wild fierce`, a wild dragon near the nest, or strike it as another player): "Your mate was killed. You may court again." A display now courts again.

## Phase 10 play-test checklist, part 3 (owner): courting a wild dragon

Run `tools/run.sh -- --nosave --start=adult --dragon=fire` (also `earth`, `water`, `ice`). New key: **R** (display). Console: `wild fire` (a wild fire adult with its lair where you stand; step 30 m away), `wild go` (to the nearest real lair), `court` (how the wild dragons of your species near you take you), `court display`, `court interest 0.9`, `court accept`, `nest spot`, `nest build`, `nest give …`. Pictures: `tools/screenshot.sh courtship_wild` → `out/courtship_wild_display.png`, `_follow.png`.

- [ ] Press R on the ground: your dragon rears up, spreads its wings high and calls (jaw open) for 1.6 s, standing still; it costs 12 stamina. Does it read as a display? Too long, too short?
- [ ] A wild adult of your species warns you (faces you, snaps). Press R before it attacks: it stops snapping and watches you from 15 m, and answers each display with its own. The HUD: "It watches you display: interest 8 %."
- [ ] Without a nest: "It will go no further: you have no nest." at 50 %.
- [ ] Build a nest, fill it (`nest give dry_grass 9`, `nest give horn 2`, `nest give stick 2` for fire), come back: it watches you at once (no new warning) and your displays count more. About 9 displays with a full nest; with a bare nest you need gifts too. Too many, too few?
- [ ] Gifts: drop (let go of Mouth 1) within 5 m in front of its mouth: a horn of another species is worth most, its favourite food (fire: lizard meat) next, a claw, a scale; its own kind's parts half; a stick or grass nothing ("takes no notice"). Is "in front of its mouth" easy to hit?
- [ ] At 100 %: "The wild fire dragon accepts you! It follows you home." It keeps 7 m behind you, flying when you fly. It does nothing at the nest yet (task 4).
- [ ] Strike it while it watches you: all interest is gone and it fights you.
- [ ] Walk off: after 10 s it goes home; the interest falls slowly (5 % an in-game hour).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two --start=adult`): the client's display is seen on the host and courts a wild dragon there.

## Phase 10 play-test checklist, part 2 (owner): nest materials

Run `tools/run.sh -- --nosave --start=adult --dragon=fire` (also `earth`, `water`, `ice`), `nest spot`, hold N to build. Console: `nest status` (what your nest holds and wants), `nest give <material> [n]`, `thing dry_grass` / `thing stick` (one at your mouth), `part horn` (a horn). Pictures: `tools/screenshot.sh nest_materials` → `out/nest_materials_bare.png`, `_full.png`.

- [ ] Tap N at your nest: "Your nest: place …, comfort 0 %, quality 50 %" and a line per material ("Dry grass 0 / 6"). Readable? Is half the worth for a bare nest right?
- [ ] Strike a dry bush (desert), a bush or reeds with the claw (right mouse): a bundle of dry grass falls in front of you. A dead tree gives sticks (4), other trees one. Is the claw the right way to gather? Can you see which plants give something?
- [ ] Bite to carry it home, let go inside the ring: "The nest takes the dry grass: comfort …", the bundle is gone and lies in the bed. Outside the ring (3.6 m from the middle) it stays on the ground.
- [ ] A part your nest does not want (a scale in a fire nest): "This nest wants no more scale." and it stays.
- [ ] The wishes: fire dry grass 6, horn 2, stick 2; water dry grass 8, scale 2, stick 2; ice stick 4, scale 4; earth dry grass 6, stick 4, claw 2. Too much carrying, too little? Horns need a dead dragon (`wild` or `dragoncorpse`).
- [ ] With everything (`nest give dry_grass 9`, …): the bed is heaped, sticks lie on the ring, horns stand round it, claws lie on it, scales in the bed. Does it look furnished? (Comfort does nothing yet; courtship and eggs use it from task 3.)
- [ ] Quit and start again without `--nosave`: the nest keeps its materials; loose sticks and grass lie where they were.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client knocks grass off a bush, carries it to its nest and both see the nest take it.

## Time menu play-test checklist (owner request, between Phase 10 tasks 1 and 2)

Run `tools/run.sh` (or `-- --save=playtest-2026-11-14`). Top right: the day and hour, and five buttons: play, pause, x2, x4, x8 (the current one is orange). Keys: P pauses / plays again, `]` faster, `[` slower. Press Esc first to free the mouse for clicking. Console: `speed`, `speed 4`, `speed pause`. Pictures: `tools/screenshot.sh time_menu` → `out/time_menu_menu.png`, `_paused.png`.

- [ ] x8: the sun moves, the egg's "Hatching in" counts down 8 times as fast, the mother brings food more often. Your food and water drain at the normal rate (only in-game time is sped up, not movement or vitals). Is that what you wanted, or should hunger speed up too?
- [ ] Pause: everything stops (the dragon, animals, the clock) and the mouse is free; play or P goes on.
- [ ] Host or join a game: only the clock shows, no buttons.

Also fixed: "ObjectDB instances were leaked at exit" on quitting. Every mother and wild dragon stayed in memory (also when removed during play) because its NPC's `on_death` callback held it; it is now bound to a key. The warning should no longer appear when you quit.

## Phase 10 play-test checklist, part 1 (owner): building a nest

Run `tools/run.sh -- --nosave --start=adult --dragon=earth` (also `fire`, `water`, `ice`). New key: **N**. Tap it: the top left of the screen shows what the spot you stand on is like as a nesting place for your species (8 s). Hold it 1.5 s: you build a nest there if the spot is good enough (50 %). Console: `nest check` (the same report, with the measured numbers; `nest check water` for another species), `nest spot` (moves you to the nearest place that suits your species; for earth and ice it digs a hollow for you), `nest spot 100` (one at least 100 m away), `nest build`, `nest list`, `nest remove`. Pictures: `tools/screenshot.sh nest_build` → `out/nest_build_report.png`, `_built.png`.

- [ ] Earth, on open forest or plains ground, tap N: "Shelter: too open", "Depth: not deep enough", "Not good enough". Is the report readable and in a good place on the screen? Do you understand what to do?
- [ ] Dig yourself a home (hold E, look down): an earth dragon needs to be 3 m down and 60 % enclosed (a pit about 7 m wide and 6 m or more deep, or a tunnel with a chamber). Tap N as you go: the percentages rise. Is it too much digging, too little? (`nest spot` shows a hollow that is good enough: 9 m deep.)
- [ ] Hold N in the hollow: "You built a nest here", and the nest (the same ring of sticks and stones as your species' nest) lies on the floor. Is 1.5 s of holding right? Should building take time, or cost something?
- [ ] Build a second nest elsewhere: the first disappears ("Your old nest is given up"). One nest a player: right?
- [ ] The other species (`--dragon=fire`: hot open land in the desert or volcanic land; `water`: within 30 m of water on the coast or in a swamp, not underground; `ice`: in the snow, 45 % enclosed, e.g. a cleft, a cave mouth or a dug hollow). `nest spot` takes you to one. Are the four different enough? Is any too easy (fire and water need no digging) or too hard?
- [ ] As a juvenile (`grow juvenile`): "Too young to build a nest". Within 25 m of your species' nest or another player's nest: "Too close".
- [ ] Quit and start again without `--nosave` (a throw-away save: `-- --save=nesttest --start=adult --dragon=earth`): the nest is still there.
- [ ] The nest does nothing yet (you still start again as an egg in the species' nest when you die). Materials, a mate, eggs and living on as your offspring come in the next tasks.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client taps and holds N the same way; each sees the other's nest.
- [ ] An older problem fixed on the way: dig a hole, fly about 350 m away and come back. Before, you could be stuck unable to move beside your hole; now you should never be. If you ever stand frozen after flying back to a dug place, tell me.

## Phase 9 play-test checklist, part 7 (owner): chased and fighting

The phase's play-test: **get chased as a juvenile; win a fight as an adult.** Console: `wild earth` makes a wild adult whose lair is where you stand (`wild fire adolescent` for another species and age); `wild` shows what each does; `npc` shows health. Pictures: `tools/screenshot.sh chased` → `out/chased_chase_earth.png`, `_chase_fire.png`; `tools/screenshot.sh fight` → `out/fight_fight.png`, `_won.png`.

- [ ] Chased: `tools/run.sh -- --nosave --start=juvenile`, type `wild fire`, walk or fly 100 m off and come back into its sight (120 m). It attacks at once. Fly away and keep flying (flap up, glide, flap again; your stamina lasts 10 s of flapping): it follows a little slower than you glide and gives up 576 m from its lair, about 40 s. Is that a chase? Too easy, too long?
- [ ] Land, turn back or fly at a hillside while chased: it catches you and you die in a few seconds. Fair?
- [ ] On the ground within 30 m of a wild earth adult a juvenile dies of the first rock (45 damage, your health is 45). In the air it does not spit rocks at you. Is the rock too much against the small?
- [ ] Fight: `tools/run.sh -- --nosave --start=adult`, `wild ice adolescent`, walk 25 m off. It warns you (it no longer flees from an adult). Attack it: it fights back with claw, teeth and frost; four hits kill it and cost you about a quarter of your health. Is that a fight or a slaughter?
- [ ] `wild fire` (an equal): strike first and keep striking (left and right mouse in turn): you win in about 4 s with half your health; it flees at 30 % health and usually dies of your last hits. Stand still instead: its strikes come 1.2 s apart and kill you in about 5 s, sooner with its fire. Can you win without knowing the numbers? Should an equal be this beatable?
- [ ] `wild earth` (130 health, 7 hits): it flees after 5 and flies off; you cannot follow fast enough on foot. Chase it by air: can you finish it? Should you be able to?
- [ ] Eat from the body (hold F) and take a horn (left mouse at its head).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client is warned, attacked and hurt by the wild dragon like the host; both can fight it together (not tested: it minds one of you at a time).

## Phase 9 play-test checklist, part 6 (owner): dragon parts

Run `tools/run.sh -- --nosave --start=adult`. Console: `dragoncorpse earth` puts a dead earth dragon in front of you (`dragoncorpse ice 0.5` a small one); `parts` shows what the nearest body still holds, what you carry and how many you tore off; `part horn` (or `claw`, `scale`, then a species and a size) puts a loose part at your mouth. Pictures: `tools/screenshot.sh dragon_parts` → `out/dragon_parts_whole.png`, `_horn.png`, `_stripped.png`, `_closeup.png` (a whole and a stripped body from above), `_loose.png` (scale, claw, horn on the ground).

- [ ] Stand at the dead dragon's head and bite (hold left mouse): a horn comes off into your mouth and the body has one horn less. Let go: it lies on the ground. Is one bite per part too easy? Should tearing take time or stamina?
- [ ] At the feet you get claws (four), at the middle of the body scales (six, each leaves a dark red patch on the flank). Can you tell where to stand for which part? When a kind is gone you get the next nearest.
- [ ] A dropped part beside the body is picked up by the next bite, before anything else is torn off: to take a second part you must step away from the first (2.5 m) or carry it off. Annoying?
- [ ] The parts are life-size (a horn about half a metre) and have no name on screen. Can you find a dropped one in grass? Do they need a glint, a label or a place on the HUD?
- [ ] Carry a part while flying: it weighs nothing to speak of (6, 2 and 1 kg). Right?
- [ ] Hold F at a loose part: nothing is eaten. Parts never rot; a body rots after 15 minutes and takes the parts still on it with it, and so does a body eaten up. Should horns be left behind when the body goes?
- [ ] Every dragon now has a claw on each foot. Do they look right on the living ones (walking, in flight)?
- [ ] Kill a wild dragon (`wild earth`, `creative on`) and strip it. `dragoncorpse ice 0.5`: a small body gives small, lighter parts; stripped, it can be carried off whole.
- [ ] Quit and start again without `--nosave`: the body has the parts it had, loose parts lie where they lay.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the other player sees the horn in your mouth, the part you drop, and the body without it; both can strip the same body.

## Phase 9 play-test checklist, part 5 (owner): dangers at the nest

Run `tools/run.sh -- --nosave` (you are an egg in your nest; your mother flies in within 20 s). Console: `mother off` sends her away (`mother on` brings one back), `spawn wolf 1 15` puts a wolf 15 m in front of you, `npc ice juvenile 20` a still dragon of another species 20 m in front of you (`npc ice adult 30`, `npc clear`), `mother` shows what she does (fights, bites, the dragon she is at), `timescale 30` hatches the egg in 4 s. Pictures: `tools/screenshot.sh nest_danger` → `out/nest_danger_broken.png`, `_fight.png`.

- [ ] `mother off`, then `spawn wolf 1 15`: the wolf runs up and bites the egg; four bites (under 5 s) kill it. The egg is gone, pieces of shell lie in the nest (90 s), "You died", and 5 s later you are a new egg beside them. Do the pieces read as a broken egg? Is dying as an egg, with nothing you can do, acceptable (it only happens without a mother)?
- [ ] `spawn deer 2 10` as an egg: the deer are not afraid of you.
- [ ] `mother on`, wait until she stands at the nest, `spawn wolf 1 20`: she runs at it and it flees or is clawed; the egg lives. Does the nest feel guarded? With several wolves (`spawn wolf 3 20`)?
- [ ] `npc ice juvenile 20`: she goes for it at once and kills it in a few seconds (claw, bite, her breath or rocks). `npc ice adult 30`: the same against an adult, no warning. Right that she never warns? Is 40 m round the nest the right range?
- [ ] `npc ice adult 60`: she leaves it alone (beyond 40 m).
- [ ] Hatch (`timescale 30`, then `timescale 1`) and walk about: she never turns on you. A strange dragon standing near you is still attacked; her claw and breath do not hurt you.
- [ ] Two windows with different species (`tools/run.sh -- --host --nosave` and `-- --connect=127.0.0.1 --name=Two --dragon=ice`; grow the visitor with `timescale 120` on the host until it flies): the visitor that comes within 40 m of the host's nest is attacked by the host's mother, and she follows it to 80 m; a visitor that strikes her from further off is chased as long as it keeps hurting her. She fights to the death (hers leaves the nest orphaned for a day). Too fierce for friends who play different species together?
- [ ] As a juvenile at your nest, with a wild adult about (`wild earth` 100 m from the nest): it leaves you and your mother alone. `grow adult` at the nest: now it warns and attacks you there (the nest shelters only the young).

## Phase 9 play-test checklist, part 4 (owner): aggression by size

Run `tools/run.sh -- --nosave --start=adult`. Console: `wild earth` makes a wild adult whose lair is where you stand (walk 30 m off first, or it starts on top of you); `wild fire juvenile`, `wild ice adolescent` for other species and ages; `grow juvenile` makes you small; `npc fire juvenile 40` puts a still dragon 40 m in front of you for it to attack; `wild` shows what each does (warnings, attacks, flights, whom it minds); `wild calm` makes them all take no notice of dragons, `wild fierce` ends that; `creative on` keeps you alive. Pictures: `tools/screenshot.sh wild_aggression` → `out/wild_aggression_warning.png`, `_attack.png`, `_fleeing.png`.

- [ ] As an adult, come within ~120 m of a wild adult inside its territory: it walks or flies up to 15 m from you, faces you and snaps its jaws. Can you tell it is a warning? (No sound or HUD sign yet.) Leave its territory (384 m from the lair) or get out of its sight: it goes home.
- [ ] Stay 10 s: it attacks: runs in, claw and bite in turn (1.2 s apart since task 7), fire, frost or water breath in reach, an earth dragon spits rocks from up to 30 m (2.5 s apart, 45 each). Too deadly, too tame? Can you win as an adult (`npc` and `wild` show its health)?
- [ ] Hit it first: it attacks at once, no warning. At 30 % health it flees (flies to the far side of its territory); after ~10 s unhurt it heals slowly.
- [ ] `grow juvenile`, then go near a wild adult: it attacks at once. Fly away: can you get away? It gives up 576 m from its lair, or when you are 200 m ahead of it.
- [ ] As an adult, go near a wild juvenile (`wild ice juvenile`): it flees from you, and comes back when you are gone (since task 7 an adolescent stands up to you instead: it warns, then attacks). Chase it: is it catchable? Should it be?
- [ ] `npc fire juvenile 40` near a wild adult: the wild one kills it. Two wild dragons (`wild earth`, walk 60 m, `wild fire adolescent`): the smaller flees or they fight.
- [ ] At your own species' nest (within 60 m) wild dragons leave you alone unless you struck them; since task 5 only while you are young (egg, hatchling, juvenile).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the warning, the attack, the wild dragon's breath or rocks, and is hurt by them.

## Phase 9 play-test checklist, part 3 (owner): hunting, eating, drinking

Run `tools/run.sh -- --nosave --start=adult`. Console: `wild earth` makes a wild dragon whose lair is where you stand (or `wild go` to the nearest real one); `spawn deer 2 60` puts deer 60 m in front of you; `wild hungry` makes every wild dragon hungry now, `wild thirsty` thirsty; `wild` shows hunger, thirst, hunts, kills, meals, drinks and how far its water is; `corpse deer` and `dragoncorpse fire` put bodies down. They still take no notice of you (aggression is next). Pictures: `tools/screenshot.sh wild_hunt` → `out/wild_hunt_eating.png`, `_drinking.png`.

- [ ] `spawn deer 2 60`, then `wild hungry`: it takes off or runs at a deer, lands near it, runs it down and claws it (about 15 to 25 s for a deer), then lowers its head and eats the body (~2.5 s for a whole deer), then goes home. Does the hunt look like a hunt? Is eating too quick to see?
- [ ] It often strikes while still landing (a swoop). Good, or does it look wrong without a swoop animation?
- [ ] `corpse deer` near a hungry one: it walks over and eats it. It also eats your kills if you leave them in its territory, and dead dragons (its fill: about a fifth of an adult's body). Wanted?
- [ ] `wild thirsty`: it flies to the nearest water (within 600 m of its lair), stands in the shallows, drinks for ~3 s and flies home. Too short a drink to notice?
- [ ] Left alone it eats about once and drinks about twice an in-game day (hungry 18 hours after a full meal, thirsty every 12). With no animals in its territory it just stays hungry (it never starves). Too little hunting to ever see, too much?
- [ ] Stand in front of it while it claws a deer: its strike hurts you too (the same rule as your own claw). Acceptable?
- [ ] The mother still drives a wolf off the nest (`spawn wolf 1 15` as an egg or hatchling): she now strikes with the same claw rule and cannot hurt her own young.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the hunt, the head go down, the body shrink.

## Phase 9 play-test checklist, part 2 (owner): wild dragons

Run `tools/run.sh -- --nosave --start=adult`. Wild dragons now live in every normal game (not only with the console). Console: `wild` lists the ones near you and says where the nearest territory is; `wild go` puts you 30 m from the nearest lair; `wild patrol` sends every wild dragon on its round now; `wild earth juvenile` makes one whose lair is where you stand; `wild off` / `on`. They take no notice of you yet and do not fight back (hunting is next, aggression after). Pictures: `tools/screenshot.sh wild_dragon` → `out/wild_dragon_resting.png`, `_patrol.png`.

- [ ] `wild go`: a dragon stands at its lair and looks about. The lair itself is not marked by anything. Does a resting dragon need more to do (lie down, sleep at night)?
- [ ] `wild patrol`: it takes off, flies a circle 200 m out and 40 m up (about 2 minutes), comes back and lands. Does the flight look acceptable from the ground and from the air beside it?
- [ ] Left alone it flies a round after every 4 to 8 in-game hours of rest (3 to 7 minutes), about three a day. Too often, too seldom?
- [ ] Fly across the land from the start (seed 1: the nearest is a fire adolescent 680 m away, lair at x -401, z 550): about one territory per 2.5 km², 2 in 5 cells of 768 m. Too many dragons, too few? Half are adults, a third adolescents, a quarter juveniles.
- [ ] They appear standing at the lair when you are within 600 m and vanish when you are 900 m away. Do you see them pop in?
- [ ] Species by biome: fire in desert and volcanic land, water on coasts and in swamps, ice in snow, earth in forest and plains. No lair within 300 m of a nest.
- [ ] Kill one (it does not fight back): its body stays, and no dragon lives there for two in-game days (40 minutes). Right?
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the same wild dragons rest and fly.

## Phase 9 play-test checklist, part 1 (owner): dragons hurt dragons

Run `tools/run.sh -- --nosave --start=adult`. Console: `npc earth` puts a still earth dragon 12 m in front of you (`npc ice juvenile`, `npc fire hatchling 6` for other species, ages and distances); `npc` lists them with their health; `npc clear` removes them. They do not fight back yet (wild dragons come next). Pictures: `tools/screenshot.sh dragon_combat` → `out/dragon_combat_still.png`, `_burning.png`, `_body.png`.

- [ ] Walk up to the still dragon and bite (left mouse) and claw (right mouse): `npc` shows its health go down (bite 25, claw 18 for a fire adult). Is it easy enough to be in reach? You can stand inside it (dragons do not collide).
- [ ] An adult takes about 6 hits (130 health for earth, 100 fire and water, 110 ice); a juvenile about 3; a hatchling one or two. Too quick, too slow?
- [ ] Breath and rocks hurt it (Q): fire sets it burning, frost slows it, the water jet shoves it along the ground. It shows no sign of being hit or burning (no flash, no tint, no health bar): how much does that matter for now?
- [ ] Kill it: it is replaced at once by its body (a dead dragon you can eat). Acceptable without a death animation?
- [ ] Left alone for 10 s it heals slowly.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): bite and claw the other player; it loses health. `setting pvp 0` on the host: nothing you do hurts, burns, slows or pushes the other player; `setting pvp 0.5` halves it. Should PvP be on or off by default?
- [ ] The mother can be killed, but not by players of her own species. Two windows: the host starts as an egg (`tools/run.sh -- --host --nosave`), a visitor of another species joins (`-- --connect=127.0.0.1 --name=Two --dragon=ice`; it is an egg in its own nest and cannot be made an adult from the host's console yet, so wait until it can fly, or use `timescale 120` on the host) and kills the host's mother: her body stays and no mother comes for one in-game day (`mother` says so, `mother on` brings one). Too harsh?

## Phase 8 play-test checklist, part 5 (owner): a whole young life

Run `tools/run.sh -- --nosave`. You are an egg in your nest; your mother flies in. Play it through without `grow`: `timescale 20` makes the egg hatch in 6 s and a day pass in a minute (hunger and thirst stay at normal speed, so growing is the only thing that speeds up); `timescale 1` to play at the real pace. `age` shows when you grow next, `mother` what she is doing. Pictures: `tools/screenshot.sh life` → `out/life_hatchling_fed.png`, `out/life_juvenile.png`.

- [ ] The play-test of the phase: egg → hatch → eat what your mother brings → walk to the water and drink → juvenile (day 2; at `timescale 20` about 2 minutes after hatching) → first flight. Does it hang together? Anything confusing without the console?
- [ ] Eating your mother's meat as a hatchling now takes under 3 s (it was 8 s). Right?
- [ ] At normal speed (`timescale 1`) a hatchling's food bar lasts 20 minutes and its water 13 minutes standing still; one meal from the mother fills two thirds of an empty food bar and she always has the next one there within ~3 minutes of you eating. So food is easy while you stay near the nest and water is your own job. Too easy? Should the mother bring less, or less often?
- [ ] Times at normal speed: egg 2 min, hatchling (cannot fly) 38 min, juvenile 60 min, adolescent 80 min, adult after 3 hours. Is 38 minutes on foot too long? Would you rather play young stages at a faster growth speed by default (`setting growth_speed 2`)?
- [ ] A juvenile's meal takes ~10 s while its ability bar has room (its own species' meat refills the bar) and ~3 s when the bar is full. OK?
- [ ] Two windows (`-- --host` and `-- --connect=127.0.0.1 --name=Two`): both start as eggs in one nest with one mother. Type `grow adult` on the host and watch the other window's egg from outside: it hatches, the mother feeds it, it grows (use `timescale 20` on the host). Does the mother look right on the client's screen too?

## Phase 8 play-test checklist, part 4 (owner): the mother

Run `tools/run.sh -- --nosave` (you start as an egg in the nest). Your mother flies in within 20 s and stands beside the nest. `timescale 30` hatches the egg in 4 s (then `timescale 1`). Console: `mother` (what she is doing, when the next trip is), `mother feed` (fetch food now), `mother off` / `on`, `spawn wolf 1 15` (a wolf 15 m in front of you), `grow adolescent` (she leaves), `egg` (she comes back). Pictures: `tools/screenshot.sh mother` → `out/mother_guard.png`, `_food.png`, `_wolf.png`.

- [ ] She flies in, lands and stands at the edge of the nest, looking about. Does the flying and landing look acceptable (she is moved by simple rules, not by the player's flight model)?
- [ ] When you hatch she flies off (250 m, out of sight for ~8 s) and comes back with meat in her mouth, about 45 s in all, then lowers her head and lays it in the nest. Walk to it and hold F. Is leaving right at the hatch good, or should she arrive with food?
- [ ] After that she fetches food every 3 in-game hours (2.5 minutes), but not while the last meat still lies there. Enough? The meat (half a portion for a hatchling) rots after half a day.
- [ ] A wolf or deer that comes within 25 m of the nest is run at and clawed. Does the nest feel safe? Is 25 m right?
- [ ] She cannot be hurt and takes no notice of other players. Acceptable until Phase 9?
- [ ] When you become an adolescent (day 5) she flies away for good. Too early, too late? (A juvenile, day 2–5, can fly and is still fed.)
- [ ] Two windows of the same species: one mother for both; another species' player has its own mother at its own nest. The client sees her fly, land, carry food and claw.

## Phase 8 play-test checklist, part 3 (owner): a new game

Run `tools/run.sh -- --nosave` (a new player; your `seed1` save keeps its adult, a new name also starts fresh: `-- --name=Egg`). You start as an egg in your species' nest. `timescale 30` hatches it in 4 s. Console: `nest` (where your nest is), `nest ice go` (fly to another species' nest), `kill`. `-- --start=adult` starts as before (adult at the spawn point); `--start=hatchling` starts in the nest already hatched. Pictures: `tools/screenshot.sh new_game` → `out/new_game_nest_egg.png`, `_nest_hatchling.png`, `_nest_new_egg.png`.

- [ ] The nest: a straw bed in a ring of sticks and stones, about 7 m across. Does it look like a nest? Easy to find again?
- [ ] Where the nests are (seed 1: fire in the desert ~340 m from the start, water on the coast, ice in the snow ~1.2 km out, earth next to the spawn): good places? Is water close enough for a hatchling (it walks ~40 m to the sea from the fire nest)?
- [ ] Die as a hatchling or older (`kill`): your body stays where you died and after 5 s you are a new egg in the nest. Right, or too harsh before Phase 10's offspring?
- [ ] Two windows of the same species (`-- --host` and `-- --connect=127.0.0.1 --name=Two`): two eggs side by side in one nest. Another species' player starts in its own nest.
- [ ] Is starting as an egg every time a good default for play-testing, or should `--start=adult` be the default until the mother exists (task 4)?

## Phase 8 play-test checklist, part 2 (owner): the egg

Run `tools/run.sh`. You still start as an adult; type `egg` in the console to become a fresh egg where you stand. `timescale 30` hatches it in 4 s. Pictures: `tools/screenshot.sh egg` → `out/egg_egg.png`, `egg_egg_rocking.png`, `egg_hatched.png`.

- [ ] The egg: speckled, in your species' colours (also `-- --dragon=water`, `ice`, `earth`), about 1.3 m tall. Does it look like a dragon egg? Is the camera right for it?
- [ ] W A S D (and Space, C) only rock the egg; nothing else works (eat, bite, claw, dig, Q). Is rocking enough to do for 2 minutes, or is 2 minutes too long?
- [ ] The HUD shows "Hatching in m:ss" instead of the bars. Readable?
- [ ] It hatches into a hatchling on the spot; the two shell halves lie there for 90 s. Good enough?
- [ ] Two windows: the other player sees your egg, sees it rock, and sees it hatch (shells too). On the client, the countdown is right.

## Phase 8 play-test checklist, part 1 (owner): growing up

Run `tools/run.sh`. You still start as an adult. Console: `grow hatchling` (also `juvenile`, `adolescent`, `adult`, or a day number like `grow 1.9`), `age` shows age, stage and when it grows next; `timescale 30` makes a day pass in 40 s. Pictures: `tools/screenshot.sh growth` → `out/growth_*.png`.

- [ ] Hatchling (3 m long, big head): slow (about half speed), cannot fly (Space does nothing; off a cliff it glides down steeply), no ability (Q), weak bite and claw, small bars. Does it feel like a baby? Is the camera close enough?
- [ ] Juvenile (half size): flies, weaker ability, shorter breath reach. Adolescent (three quarters): nearly an adult.
- [ ] With `timescale 30`, `grow 1.95`: after a few seconds it becomes a juvenile (the model and bars change; each bar keeps its share).
- [ ] Days to grow up (adult on day 9 = 3 hours of play at normal speed): too slow, too fast?
- [ ] `kill` as a juvenile: the body left behind is half size. (Since task 3 you then start again as an egg in the nest.)
- [ ] Two windows: the other player sees you shrink and grow when you use `grow` on the host (only the host can).

## Phase 7 play-test checklist, part 5 (owner): dead dragons

Run `tools/run.sh` (fire; also `-- --dragon=water` etc.). Console: `dragoncorpse fire` (or `water`, `ice`, `earth`; `dragoncorpse fire 1 30` rots in 30 s) puts a dead dragon in front of you; `setvital energy 5` empties the bar; hold F to eat. `kill` (wait 5 s): your body stays where you died. Pictures: `tools/screenshot.sh ability_fire` (also `_water`, `_ice`, `_earth`) → `out/ability_*_dragon_corpse.png`.

- [ ] A dead dragon looks like that species lying on its side, a little darker. Good enough?
- [ ] Eating a dead dragon of your own species fills the bar fast (~25 a second; a whole one is 540, five bars); another species' body gives food only. Too strong?
- [ ] It is 360 food (9 portions), cannot be carried (900 kg), rots in 15 minutes. Fire cooks it, frost freezes it, wolves come to eat it.
- [ ] Die (`kill`) and come back: your old body lies where you died. Is leaving a body behind wanted (until Phase 8 makes death an egg)?
- [ ] Two windows: the client sees the dead dragon and sees it shrink as the host eats it.

## Phase 7 play-test checklist, part 4 (owner): recharging the bar

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Console: `setvital energy 5` empties the bar, `food lizard_meat` (also `fish_meat`, `goat_meat`, `boar_meat`, `fire_pepper`, `reed_shoots`, `frost_berries`, `crystal`) puts a portion in front of you, hold F to eat. Pictures: `tools/screenshot.sh ability_fire` (also `_water`, `_ice`, `_earth`) → `out/ability_*_<plant>.png`.

- [ ] Fire: lizards (desert, volcanic) give ~30 each; fire pepper bushes (red, volcanic and desert) ~36 a bush. Water: fish ~30 each; reeds (swamp, coast) ~30. Ice: a goat (snow) ~45; frost berry bushes (pale blue, snow) ~36. Earth: a boar (swamp, forest) ~44; crystal outcrops (grey rock with green crystals, forest and plains) ~36. Enough? Too easy to find?
- [ ] Eating your own food while full of food and water still works (for the bar); other species' food gives food only. Crystal is eaten only by earth dragons.
- [ ] Energy-rich food takes longer to eat (25 energy a second) while the ability bar has room; with a full bar it is eaten as fast as plain meat (changed in Phase 8 task 5). OK?
- [ ] Do the new plants look like what they are? Are they too rare or too common?

## Phase 7 play-test checklist, part 3 (owner): what abilities do

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Console: `spawn deer 3` puts animals in front of you, `corpse deer` a corpse, `ability` shows hits and counts, `creatures` shows burning/slowed animals, `setvital energy 100` refills. Pictures: `tools/screenshot.sh ability_fire` (also `ability_water`, `ability_ice`, `ability_earth`) → `out/ability_*.png`.

- [ ] Fire on a deer: it takes ~20/s, turns orange and keeps burning 4 s after (5/s), and runs from you. A rabbit burns to death and leaves a corpse. Too strong, too weak?
- [ ] Fire on a corpse: it turns dark (cooked) and gives half as much food again (only once).
- [ ] Fire on a berry bush: the berries are gone (the bush still shows them, a known issue); eating there gets nothing.
- [ ] Water jet on a deer: little damage (6/s), but it is shoved away along the jet. Water on a bush you ate bare: it is full again at once.
- [ ] Frost on a deer: 12/s, it turns pale blue and crawls at 30 % speed for 5 s. Frost on a corpse: pale blue, does not rot for 10 minutes.
- [ ] Earth: a rock on an animal hits for 45 (a deer twice); one landing next to an animal hurts it too (1.5 m); every rock on the ground knocks a small crater. Too many craters?
- [ ] Earth: hold E to dig, then also hold Q: bigger, faster bites (×1.6), the bar drains (~10 s from full), no rock is shot. Useful?
- [ ] Two windows: the other player's breath hurts you (fire burns, frost slows you, water shoves you); damage between players follows the `damage` setting. Is being slowed or pushed by another player annoying?

## Phase 7 play-test checklist, part 2 (owner): the ability key

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Hold **Q**. The bar is the violet one, now labelled "Ability". The breath does nothing to animals or plants yet (next task); this is about feel and look. Console: `ability` (bar, seconds breathed, shots), `abilities` (all numbers), `setvital energy 100` to refill, `ability water_jet` to try another breath on the same dragon. Pictures: `tools/screenshot.sh ability` → `out/ability_*.png`.

- [ ] Fire: hold Q: orange puffs stream from the mouth where you look, jaw open. A full bar lasts about 8 s. Does it look like fire breath? Too big, too small, too sparse?
- [ ] Water jet (narrow, long, blue) and frost breath (wide, short, white): different enough?
- [ ] Hold Q until the bar is empty: the breath stops and does not restart until you let go and press again; with an empty bar a press only gives a small grey puff.
- [ ] The bar comes back by itself very slowly (0.2/s, ~8 min empty to full). Eating the right food will be the real refill (task 4). Is the slow trickle acceptable meanwhile?
- [ ] Earth: each press spits a rock (~15 from the bar, 0.8 s apart, six from full) on an arc toward where you look; dust where it lands. Aiming fine? Rock too big?
- [ ] Creative mode: abilities cost nothing.
- [ ] Two windows: the other player's breath and rocks are visible.

## Phase 7 play-test checklist, part 1 (owner)

Play each species: `tools/run.sh -- --dragon=water` (also `ice`, `earth`; `fire` is the default). Console `dragontypes` lists the numbers. Pictures without playing: `tools/screenshot.sh dragon_types` → `out/dragon_types_*.png`.

- [ ] Do the four look different enough (colours, horns, back ridge, tail end: fire spade, water fin, ice spikes, earth club; water has head fins, earth is bulky with short wings)?
- [ ] Water: swims much faster (7.5 / 11 m/s with Shift) and goes up and down fast; slower on land and in the air.
- [ ] Ice: glides further (sinks 1.7 m/s instead of 2.2), more stamina (120), hunger slower.
- [ ] Earth: slow in the air (sprint 20 m/s, climbs slower), strong bite and claw (a deer in two claws), carries more, digs much faster (3 bites a second, bigger).
- [ ] Are the differences too small, too big? Any species no fun?
- [ ] Ability key: `Q` was chosen for abilities because `F` is already eat. OK, or would you rather have another key?

## Phase 6 play-test checklist, second half (owner)

Run `tools/run.sh`. Console: **`** (backquote).

- [ ] Hunt, carry home, eat: kill a deer (bite and hold, or claw), keep holding Mouse 1 and fly it somewhere, release, hold F. The corpse shrinks while you eat and goes when eaten up; the food bar rises by ~60 for a deer.
- [ ] Corpses look like the animal lying dead on its side (`corpse deer`, `corpse boar 1.3`, `corpse wolf`, `corpse fish`…). Good enough?
- [ ] A corpse left alone rots away after 10 minutes of game time (`corpse rabbit 1 20` rots in 20 s). Is 10 min right? (Corpses do not look different while rotting.)
- [ ] Wolves come and eat a corpse you leave lying (`spawn wolf 2` near one).
- [ ] Leave a half-eaten corpse, quit, start again: it is still there, the same size.
- [ ] Two windows: the client sees the corpse shrink when the host eats it, and both see it rot away.

## Phase 6 play-test checklist, first half (owner)

Run `tools/run.sh`. Console: **`** (backquote). New controls: **left mouse** = bite (hold = keep gripping / carry / cling to a tree), **right mouse** = claw strike. Animals appear by themselves round you.

- [ ] Walk or fly round forest, plains, snow, desert, swamp and the coast: are there animals (deer, goats, boars, rabbits, lizards, wolves, fish)? Too many, too few? (`fauna` counts them; `creatures` lists the nearest.)
- [ ] Do the animals look like what they are? (`spawn deer 3`, `spawn wolf`, `spawn rabbit`… puts them in front of you.)
- [ ] Deer and goats run from you in herds, rabbits zigzag, wolves chase deer and rabbits and eat the kill, fish scatter when you swim or skim the water. Believable?
- [ ] Land next to a deer and bite (left click): it is held and dies in your jaws; keep holding and fly: it hangs from your mouth and you climb slower. Release to drop it. Is the bite reach (2.5 m from the lowered mouth) easy enough to hit?
- [ ] Swoop down on a rabbit and bite it in passing. Possible?
- [ ] Claw (right click) at animals in front of you: hits feel right? Three strikes for a deer.
- [ ] Drop the corpse and hold F to eat it (it is a meat lump for now). 
- [ ] Find a berry bush (dark-red dots on a bush, forest and plains) and hold F at it: food goes up, then the bush is bare for a while. Cacti in the desert give water.
- [ ] Fly next to a tree trunk and click with nothing to bite: the dragon clings to the tree; release to drop off. Useful? Does it look acceptable?
- [ ] Two windows (host + client): the client sees the same animals moving, sees the host carrying a corpse, and can bite and carry itself.
- [ ] Frame rate with animals about (it should not change).

## Phase 5 play-test checklist, second half (owner)

Run `tools/run.sh`, open the console with **`** (backquote).

- [ ] `kill`: the dragon drops and lies on its side, "You died. Back in 5 s", then it is back at the spawn point with full bars. Is 5 s right? Does the body look dead enough?
- [ ] `hurt 30` takes 30 health; it comes back slowly while food and water are above half.
- [ ] Fly high, hold C to dive straight into the ground: you lose ~16 health (gliding or braking down costs nothing). Too harsh, too soft?
- [ ] `setvital food 0` and `setvital water 0`: you starve to death in about 50 s, then respawn.
- [ ] `difficulty easy` / `hard`, `settings`, `setting hunger 3`: drain changes as expected? Are the presets sensible?
- [ ] `creative on`: bars fill, "Creative" tag, nothing drains, you can flap forever, dives and `kill` do nothing. `creative off` brings it all back. Creative mode is safe?
- [ ] Quit while hungry (`setvital food 20`), start again: still hungry, same difficulty.
- [ ] Two windows (host + client): when the client dies (`kill` works only on the host's own dragon, so starve the client: let the host type `setting hunger 100` and wait), the host sees its body on its side; the client sees the death message and comes back. `setting` changes on the host show on the client (Creative tag).

## Phase 5 play-test checklist, first half (owner)

Run `tools/run.sh`. Press **`** (backquote, left of 1) for the debug console: `help` lists commands; `vitals`, `setvital <stat> <value>`, `food [meat|berries] [count]`. Hold **F** to eat food in front of you or drink at water.

- [ ] HUD bars (bottom left): readable, in the way, right size? The small dot in the screen centre helps aiming (digging, eating)?
- [ ] Food runs out in 30 min and water in 20 min standing still (faster when busy). Too fast, too slow? (`setvital food 5` to try being hungry.)
- [ ] `food meat` puts a chunk in front of you; hold F: the head goes down and food fills. Is F a good key?
- [ ] Walk to the shore or swim, hold F: water fills. Should sea water count as drinkable?
- [ ] With food at 0 (`setvital food 0`) health drops ~1 per second.
- [ ] Hold Space + Shift + W: after ~7–8 s of sprint-flapping you are exhausted (stamina bar flashes) and cannot climb; you can still glide. Normal flapping lasts ~12 s. Feels right? Should gliding recover stamina?
- [ ] Exhausted on the ground you cannot run (Shift does nothing) until stamina is back to a quarter.
- [ ] Digging costs a little stamina per bite (~25 s of non-stop digging from full).
- [ ] Two windows (host + client): the client's bars move, it gets exhausted too, and the host sees the client's dragon eating.

## Phase 4 play-test checklist (owner)

Run `tools/run.sh`. The world is now saved: in `~/.local/share/godot/app_userdata/DragonLife/saves/seed1/` (another world: `-- --seed=5` saves to `seed5`; `-- --nosave` for a throw-away game). Hold **E** to dig where the screen centre points (within ~5 m of the dragon's chest).

- [ ] Is **E** a good dig key? Is aiming with the camera centre easy enough without a crosshair?
- [ ] Dig straight down into a pit, then a sloping tunnel (look ahead and down, hold E, walk forward). Digging speed (2 bites a second, each ~3.6 m wide) too fast or too slow?
- [ ] Dig a chamber big enough to turn around in. Do you get stuck on bumps in your own tunnel?
- [ ] Debris thrown out of the hole, claws raking: visible and good enough? Tunnel walls turn rock-coloured a few metres down.
- [ ] Trees and bushes standing where you dig disappear?
- [ ] Quit (close the window), start again: the tunnel and chamber are still there, and the dragon is back where it was.
- [ ] With a second window (`tools/run.sh -- --host` and `tools/run.sh -- --connect=127.0.0.1 --name=Two`): the other player sees your holes being dug (and the debris); a player joining later sees holes dug before they joined.
- [ ] Dedicated server: `tools/server.sh`, join, dig, type `quit` + Enter in the server's terminal, start it again and join: holes still there.

## Phase 3 play-test checklist (owner)

Two copies of the game on one computer (or two computers on the same network; the host's firewall must let UDP port 24555 in):

1. `tools/run.sh -- --host` (first window, the host plays too)
2. `tools/run.sh -- --connect=127.0.0.1 --name=Two` (second window; from another computer use the host's IP address)

Or a headless server and two players: `tools/server.sh`, then `tools/run.sh -- --connect=127.0.0.1` twice.

- [ ] Both windows show both dragons, standing a few metres apart at the start.
- [ ] Fly around each other. Does the other dragon move smoothly (no jerks or stutter), flap, glide and land like your own?
- [ ] Does your own dragon still feel exactly like singleplayer (no lag, no snapping back)?
- [ ] Fly more than 1.5 km apart: the other dragon disappears; fly back and it reappears.
- [ ] Close the second window: its dragon disappears from the first.
- [ ] Close the host while the other is connected: the other window closes (there is no menu to fall back to yet).
- [ ] Optional, between two computers: does it still feel smooth?

## Phase 2 play-test checklist (owner)

Run `tools/run.sh` (another world: `tools/run.sh -- --seed=5`). Click to capture the mouse, Esc to release.

Controls: mouse = look, W A S D = move, Shift = run / fly faster, Space = take off and flap (hold), release Space = glide, C = dive (in water: swim down), S in the air = brake, mouse wheel = zoom, F3 = free camera.

- [ ] Stand still and move the mouse: does the head look around while the body stays? Feels right?
- [ ] Walk and run (Shift). Speeds right? Turning too slow or too fast? Does the leg animation look acceptable?
- [ ] Hold Space to take off; hold W + Space to fly; release Space to glide. Is the glide too floaty or too short (now 8 m forward per 1 m down)?
- [ ] Glide down a mountain, dive with C and pull out. Hold S to brake and land. Is landing easy enough?
- [ ] Steering in the air (the dragon turns toward where the camera looks while W is held): good, or would you rather steer differently?
- [ ] Swim: walk into the sea, swim, C to go under, Space at the surface to take off.
- [ ] The dragon's look: shape, size next to trees, colours, folded wings, flapping.
- [ ] Camera: distance, height, behaviour near cliffs and in caves.
- [ ] Any stutter or jitter of the dragon or camera while moving?

Pictures without playing: `tools/screenshot.sh dragon_model` (every pose), `dragon_flight`, `dragon_swim`, `dragon_walk` → `out/`.

## Phase 1 play-test checklist (owner)

F3 switches to the free camera (WASD, Space up, C down, Shift fast) — or just fly the dragon.

- [ ] Fly over forest, plains, desert, swamp, coast, snow and volcanic land. Do they look different enough? Are biomes too small or too large (now roughly 1 km patches)?
- [ ] Mountains and valleys: good shapes? Too steep, too tall, too rare?
- [ ] Find a cave mouth and go inside. Big enough for the dragon? Too many or too few?
- [ ] Sea and lakes look acceptable?
- [ ] Trees, bushes, rocks: density and size right next to the dragon (about 9 m long)?
- [ ] Does the frame rate hold while flying fast?

There is no on-screen console yet, so biomes cannot be jumped to in a normal run; screenshots of each are produced by `tools/screenshot.sh biomes` and `tools/screenshot.sh flora` in `out/`. Day and night: `tools/screenshot.sh daynight` (a full day takes 20 minutes in a normal run).

## Last session (2026-11-16, Phase 13 task 7)

- Play-test item applied: caves no longer hum or drip; every effect echoes in a cave (a reverb on the Effects bus by how far in) and sounds from outside fade out, silent deep in (`AmbienceRules.echo`, `outside_gain`; `Ambience.heard_from`). Scenario `ambience` (39 checks), `test_ambience_rules` (+1).
- Task 7 done: release builds. `export_presets.cfg` (Linux, Windows; committed), version 0.13.0 in project.godot, `tools/setup.sh --templates`, `tools/export.sh` → `build/0.13.0/` (folders + .tar.gz/.zip, `server.sh` / `server.bat`, README), smoke test on the exported Linux build (scenario `release`; its `server.sh` answering a bot, `tests/multiplayer/smoke.gd`; saves on `quit`), `tools/check.sh export`. Release builds flush stdout on print (the server's log was empty until it quit). The Windows build was not run here (no Wine).
- The full check found three scenarios broken since the flight play-test: scripted dragons had kept the player's flight controls. Fixed (`PlayerController.enabled` clears `player_flight`); `dragon_flight` pulls out of its dive with the player's controls. `corpse` and `dragon_flight` pass again.
- `chased`: since juveniles' flapping costs ×2 stamina (play-test 2026-11-15), a fleeing juvenile is caught ~550 m out by a fire adult's breath (an earth adult never gets within 70 m). The owner accepted it; `chased` now expects the fire adult to catch it.
- `tools/check.sh` passed in full after the fixes: 623 unit tests, 66 scenarios, the multiplayer test and the export smoke test; 40 min 45 s.

## Session before (2026-11-15, Phase 13 task 6)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 6 done: the balance pass. `BalanceTable` (plain: stages, foods and prey, the mother's food, levels along a typical life, fights against wild dragons by stage), console `balance [section] [species]`, the table in `docs/design/polish.md` "Balance table". `test_levelling_balance` now uses its life model.
- Outliers fixed: the mother (and a mate) brought a hatchling ~3× and a juvenile ~4.5× what it used; now after a new young one's first meal she fetches only when one has room for half its share (`MotherBrain.HUNGRY_ROOM`, `is_hungry`, a `hungry` count in the needs). The first level came ~40 real minutes after hatching; new `LevellingDef.xp_stage` (30 per stage reached, hatching too) brings it at ~21 (ice ~25); level 5 on the adult day for every species. Decisions in DECISIONS (Phase 13 task 6).
- Tests: `test_balance_table` (6), `test_mother_brain` (+3). Quick check passed: 606 unit tests; scenarios mother, life, family, brood, mate, bloodline, xp, growth, egg, upgrade (11 min 45 s). In `life` the first food still comes 44 s after hatching; while it grows at a high time scale the mother now makes no more trips (it is not hungry: hunger does not run with the time scale).

## Two sessions before (2026-11-15, Phase 13 task 5)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 5 done: the performance pass. `PerfStats` (time per part, ms per second; console `perf`) on the session's tick (in laps) and the per-frame nodes; scenario `perf_full` (juvenile at the nest with mother, animals, sound and music, then flight past a wild lair); `tools/run_perf_server.sh` (dedicated server + 4 spread bots, `tests/multiplayer/perf.gd`); `flythrough` lists its slow frames; `spikes/perf_bench.gd` times single calls.
- Everything was within budget: full scene avg ~1.4 ms, p99 2.5–3.0 ms (real renderer, uncapped); `flythrough` avg 1.4 ms, p99 5.3 ms, worst 13–16 ms (engine-side terrain arrival, accepted); server with 4 spread players 1.45 ms per tick. Fixes to the biggest server cost (animals): near animals step 10×/s (was 20), one terrain sample per step, states packed once per send (animals' server cost −30–45 %); the game-start sound bake runs in parallel. Results in DECISIONS (Phase 13 task 5).
- Tests: `test_perf_stats` (5); scenario `perf_full` (10 checks). Quick check passed: 597 unit tests (`test_fauna`'s step-rate test updated for 10 steps a second); scenarios flythrough, perf_full, fauna, fauna_spawn, hunt, chased, corpse, mother, nest_danger, sounds, sound_cues, ambience, music; mp (15 min). The game-start sound bake: 0.79 s (was ~1.0 s).

## Three sessions before (2026-11-15, Phase 13 task 4)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 4 done: music made in code. `MusicRules` (plain: three moods — day D major pentatonic, night A minor pentatonic slower and sparser, danger E "in" scale fast with a low pulse —, danger from low health, being hurt or a growl heard, the melody's random walk, phrases ending on the root, piece and quiet lengths), `MusicComposer` (plain, seeded: notes per beat), `Music` node (`Main/Music`, only with a screen and a player: a looping drone that fades to a new root, 8 voices, all on the Music bus; quiet → piece → quiet; danger breaks the quiet at once and ends 8 s after it passes; nothing networked). 4 instrument recipes (`music_drone`, `music_pad`, `music_pluck`, `music_bell`) baked on worker threads when the music starts (~40 frames), not at game start. Console `music`.
- Tests: `test_music_rules` (9); scenario `music` (44 checks). Quick check passed: 592 unit tests; scenarios music, ambience, sounds, sound_cues, menu_flow, options (2 min 47 s).

## Four sessions before (2026-11-15, Phase 13 task 3)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 3 done: ambience. `SoundDef.loop` + tremolo layer keys (loops cross-faded end into start), `AmbienceRules` (plain: wind by speed and height, water nearness from the terrain formula, caves by depth and enclosure, wildlife call rates by biome, daylight, cave and height), `Ambience` node (`Main/Ambience`, the camera is the ear, measures 4×/s, 3 flat loops + 4 3D call players, `busy` ratio; nothing networked, none on a server). Biomes name `day_calls`/`night_calls` with rates. 12 new recipes (wind, surf, cave_hum, drip, bird_chirp, bird_warble, gull, crow, owl, crickets, frog, cicada). Console `ambience`.
- The ambience's sounds bake on worker threads when it starts (~30 frames), not at game start (`SoundBank.warm(skip)`): game start still bakes the other sounds in ~1.0 s (measured; task 2's recipes had already raised it from task 1's 0.4–0.5 s).
- Tests: `test_ambience_rules` (6), loop/tremolo/background-bake tests in `test_sound_synth` (+5); scenario `ambience` (37 checks). Quick check passed: 583 unit tests; scenarios ambience, sounds, sound_cues, daynight, biomes (78.5 s; ambience, sounds, sound_cues rerun after the background bake).

## Five sessions before (2026-11-15, Phase 13 task 2)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 2 done: `Session.cue` (server: plays on the host in reach, one unreliable RPC to each client in reach; protocol 18), `cue_for` (flat, one player), `play_local` (shots, no network); `SoundCueRules` (reach, pitch, hearers, per-target gate), `SoundCues` (8 pooled 3D players + a flat one), `UiSounds` autoload (every button clicks). Cued: hits on dragons and animals, the grunts of others' dragons, animal cries and deaths (`FaunaDef.cry_sound`), the wild growl, the mother's call, egg cold, level up, nest built. Breath roars (`AbilityDef.sound`, from the `breathing` flag) and shot launch/landing (`sound`, `hit_sound`) play locally. 16 new recipes.
- Tests: `test_sound_cue_rules` (5), breath in `test_dragon_sound_cues`; scenario `sound_cues` (32 checks); sound checks added to ability_fire, ability_earth, mother, wild_aggression, nest_build, brood, menu_flow and the mp test (level chime only to its player; a growl only to those in reach). Quick check passed: 572 unit tests, 17 scenarios (15 min 41 s), mp (rerun after correcting the new mp check, which first counted BotB's own earlier level-up).

## Six sessions before (2026-11-15, Phase 13 task 1)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Phase 13 started: design note `docs/design/polish.md` (7 tasks: sound engine and body sounds, server cues and other effects, ambience, music, performance, balance, exports); ROADMAP has one box per task.
- Task 1 done: sounds are made in code. `SoundDef` recipes in `content/sounds/` (13: wing beat, footstep, land, splash, paddle, dig, chomp, bite snap, claw swipe, death, call, hurt, egg knock), `SoundSynth` (layers of waves and filtered noise → 16-bit 22 kHz samples), `SoundBank` (baked at game start, ~0.4–0.5 s), `DragonSoundCues` (plain: which sounds a dragon's state gives, timed to the drawn wing beats and strides), `DragonSounds` (four 3D players on the Effects bus, pitch by size), console `sound`.
- Tests: `test_sound_synth` (10), `test_dragon_sound_cues` (11); scenario `sounds` (28 checks, also with the real renderer). Quick check passed: 566 unit tests; scenarios sounds, dragon_flight, dragon_walk, dragon_model, egg, courtship_wild, menu_flow (3 min 21 s).

## Seven sessions before (2026-11-15, Phase 12 task 5)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Task 5 done, Phase 12 complete: `KeyBindings` (an override per action on top of `InputDefaults`, a key or a mouse button; a used key is swapped; `flap` + `ascend` move together; Esc reserved; `options.cfg` section `keys` by name, a file with shared keys falls back to the defaults; `apply()` writes the `InputMap`), `GameOptions.keys`; the Options screen's tabs *General* and *Controls* (click, press, Esc cancels, *Reset to defaults*; nothing in use before Apply); `InputDefaults.key_name` through `KeyBindings.shown` ("]" not "BracketRight"); the console leaves its key alone while a key is awaited.
- Tests: `test_key_bindings` (15); `test_input_defaults` also allows key codes in `key_bindings.gd`; scenario `menu_flow` (67 checks, also with the real renderer: screenshots `controls`, `game`, `loaded`).
- `tools/check.sh` passed in full: 545 unit tests, 60 scenarios and the multiplayer test; 36 min 52 s.

## Eight sessions before (2026-11-15, Phase 12 task 4)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Task 4 done: `GameOptions` (values, `user://options.cfg` with `version` 1, bad values keep their defaults, `active()`, `apply_engine`: Master/Music/Effects buses made in code, volumes, window mode and size, vsync, MSAA), read and applied once per run in `Main` before the menu (not for `--scenario` runs). `OptionsScreen` (Sound, Picture, Game; Back/Esc drops, Apply writes and applies), from the start menu (*Options*) and the pause menu (*Options* is no longer greyed). `World.use_options` (terrain view distance and viewers, terrain detail distance, shadows, plants' range via `FloraLayer.set_range_scale`), `Main.use_options` (also `Session.autosave_every`). New game and Join start with the name from the options. Defaults are the look before options.
- Tests: `test_game_options` (10); scenario `options` (47 checks headless, 53 with the real renderer: screenshots `start`, `pause`); `pause_menu` now checks that Options can be pressed. Quick check passed: 529 unit tests; scenarios options, pause_menu, start_menu, menu_join, flora (28 s).

## Nine sessions before (2026-11-15, Phase 12 task 3)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Task 3 done: `PauseMenu` (Resume, Options greyed until task 4, Save — server with a save only; the status line says when it last saved —, Main menu / Leave game — saves first —, Quit game — saves first; `quit_action` replaceable), opened by `Main` on Esc when the console and upgrade screen are closed; it pauses singleplayer through `TimeControl` and restores the state it found; it swallows the game's input and turns the controller off while open. `Session.saved(message, auto)`, `Session.last_saved_msec`, `Session.autosave_every` (0 = off; ready for the option); an explicit save is not repeated by `_exit_tree` in the same tick. HUD: a quiet "Saved" at the bottom right for 2.5 s after any save.
- Tests: `test_save_notice` (2); scenario `pause_menu` (43 checks; also with the real renderer: screenshots `open`, `hosted`). Quick check passed: 519 unit tests; scenarios pause_menu, menu_join, start_menu, time_menu (24 s); also upgrade_screen, hud, save_reload alone.

## Ten sessions before (2026-11-15, Phase 12 task 2)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Task 2 done: New game and Load can host (Players choice, Port; `GameSetup.host` / `port_text` / `host_problem` / `apply_host`); the start menu's Join page (`JoinSetup`, `NetConfig.parse_address` / `port_from_text`) and Connecting page (Cancel); `Session.end(reason)` (once), `Session.connect_timeout` (10 s without a welcome = "Could not reach"), `Session.start_error` (shown by the menu when a start fails, e.g. a port in use); `Main.leave_game(reason)` reloads the main scene with a static flag and shows the menu with the reason; a client whose server goes away, refuses it or cannot be reached (also one started with `--connect`) comes back to the menu.
- Bug fixed: a dedicated server told `quit` hung until its standard input closed (its reading thread waited for the next line); the thread now stops after `quit` (also gone: the "Thread object is being destroyed" warning).
- Tests: `test_join_setup` (4), `test_game_setup` (+1); scenario `menu_join` (34 checks: starts a real dedicated server process; unreachable, joined, refused, server quits, hosted new game, hosted load; also with the real renderer). Quick check passed: 517 unit tests; scenarios menu_join, start_menu; multiplayer test (2 min 49 s in all).

## Eleven sessions before (2026-11-15, Phase 12 task 1)

- No play-test feedback had been given, so nothing was changed for Phases 1–11.
- Phase 12 started: design note `docs/design/menus.md` (five tasks: start menu and saves; host and join; pause menu and autosave; options; key rebinding and the whole-way scenario).
- Task 1 done: `NetConfig.wants_menu` / `given` / `world_settings`, `GameSetup` (seed from text, problems, config), `SaveCatalog` (list with summaries, describe, delete, clean and unique names, config for a save), `world.json` format 3 (`player`, `start_stage`; migration), `Session._open_save` takes the dragon type and start stage from the save unless typed, a new world gets the chosen difficulty and mode, `MenuKit`, `StartMenu` (main, new game, load, confirm delete), `Main.start_game` / `show_start_menu`, `Scenario.wants_menu_of` (`const MENU := true`).
- Tests: `test_game_setup` (4), `test_save_catalog` (6), `test_net_config` (+2), `test_save_migrations` (+1); scenario `start_menu` (35 checks; also with the real renderer: screenshots main, new_game, load). Quick check passed: 512 unit tests; scenarios start_menu, save_reload, upgrade_screen, xp, hud.

## Twelve sessions before (2026-11-15, Phase 11 task 4)

- No play-test feedback had been given, so nothing was changed for Phases 1–11. (`docs/next_prompt.txt`, untracked, is an old resume prompt, not feedback; left alone.)
- Task 4 done, Phase 11 complete: scenario `bloodline` levels the parent and buys an upgrade before it dies (the heir has 25 % of the XP, no ranks, plain health; saved and loaded, the egg has 25 % of the hatchling's; a new line 0); the multiplayer test's levelling part (XP and the level line on BotA's client, two buys from the client through `Session.ask_upgrade`, a refusal for points, the client's ranks, health and bar match the server; BotB's heir XP on its client); `test_levelling_balance` (levels by the adult day per species, an adult's pace, juvenile/adolescent fight power against a plain adult).
- Balance: `xp_per_kg` 0.25 → 0.5 (hunting was a quarter of a day's XP; level 10 took 17–20 days after the adult day, now 11–14). DECISIONS, ADDING_CONTENT (balance test for new upgrades) and the design note updated.
- `tools/check.sh` passed in full: 499 unit tests, 55 scenarios and the multiplayer test (200 checks on the server); 36 min.

## Thirteen sessions before (2026-11-15, Phase 11 task 3)

- No play-test feedback had been given, so nothing was changed for Phases 1–11.
- `tools/check.sh` now times every part (`out/check_times.csv`) and takes scenario names for a quick check; at the owner's request the full check runs only at the end of a phase (CLAUDE.md).
- Task 3 done: action `upgrades` (U); `UpgradeScreen` (level, XP bar, points, a row per upgrade with pips, cost, "now → next", Buy greyed when it cannot be bought); `UpgradeRules.blocked`, `group_of`, `shown`, `preview`; `Session.ask_upgrade` (screen and console); `InputDefaults.key_name`; the level-up line says to press U; a click does not capture the mouse while the screen is open.
- Found on the way: with no points every row said "costs 1 point, you have 0" and the panel ran off a 720p screen; only reasons about the upgrade itself are written under a row now, and the rows scroll if the screen is too low.
- Tests: `test_upgrade_rules` (+3), scenario `upgrade_screen` (24 checks, with the real renderer: screenshots level1, open, spent). Quick check passed: 495 unit tests; scenarios xp, upgrade, upgrade_screen, time_menu, hud, brood.

## Fourteen sessions before (2026-11-15, Phase 11 task 2)

- No play-test feedback had been given, so nothing was changed for Phases 1–11.
- Task 2 done: `UpgradeDef` (kind `upgrades`, checked by the registry) and six upgrades in `content/upgrades/` (tough_hide, endurance, strong_claws, digger, inner_fire, lean_body; 5 ranks, 1 point each); `UpgradeRules` (factors per group, `apply` after the stage, `apply_ability`, points spent and left, `refusal`, `bought`); `Dragon.regrow()` (also used by `set_stage`); `Session.buy_upgrade` / `reset_upgrades` / `upgrade_points`, RPCs `request_upgrade` and `player_upgrades` (protocol 17); a new life clears the ranks; loading applies the ranks before the bars; console `upgrade [<id>|reset]`, `xp` shows the points left.
- Tests: `test_upgrade_rules` (8); scenario `upgrade` (25 checks: health +10 % keeping its share, a bite on an NPC dragon 25 → 30 with two ranks of strong claws, breath +10 %, food drain −6 %, digging 7 → 12 bites in 3 s at the server's rate gate with digger 5, refusals, reset, save record and load, a new egg has none).
- `tools/check.sh` passed in full: 492 unit tests, 54 scenarios and the multiplayer test.

## Fifteen sessions before (2026-11-15, Phase 11 task 1)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Phase 11 started: design note `docs/design/levelling.md` (four tasks: experience, upgrades as data, the upgrade screen, bloodline/multiplayer/balance).
- Task 1 done: `LevellingDef` + `content/levelling/default.tres`, `LevelRules`, `Experience` (`Dragon.experience`), XP from eating (`FeedRules.take_in` returns the food taken), animal kills (the fauna `died` event's killer), dragon kills (`CombatService.hurt_dragon`), whole days of age (`Session._grow`), hatches and young raised (`BroodService._grow`, `Session.give_family_xp`); `Session.give_xp` with the new world ratio `xp_gain` and a HUD line on a new level; a new life starts at 0 XP, an heir keeps 25 %; the HUD's XP bar and level; `player_xp` (protocol 16); `players.json` format 5 (`xp`, `upgrades`; migration); console `xp`.
- Tests: `test_level_rules` (8), `test_save_migrations` (+1), `test_world_settings` (+1), `test_world_save` (XP in the round trip); scenario `xp` (14 checks; also with the real renderer: screenshot `level2`).
- Found on the way: the level-up line replaced other HUD news given at the same moment (a young raised gives 150 XP, so "Your young is grown" vanished; `brood` failed). The level line is now added under the lines shown (`NestService.tell(…, append)`, `say_more`, RPC `nest_answer_more`).
- `tools/check.sh` passed in full except `brood` (above); after the fix `brood`, `xp`, the unit tests (484) and the multiplayer test were run again and pass: 484 unit tests, 53 scenarios and the multiplayer test.

## Sixteen sessions before (2026-11-14, Phase 10 task 7)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 7 done, Phase 10 complete: `PairRules` + `PairSide`, pairing in `CourtshipService` (displays answered within 8 s, `try_pair`), `BuiltNest.partner` / `belongs_to` / `owners` / `other_of`, `NestService.nest_of` finds shared nests, `pair`, `leave`, `same_family`, `tell_family`; both of a pair lay, warm, are followed and told; they and their nest's NPCs cannot hurt each other (`CombatRules.can_hurt` honours family between players); a player of a pair that dies with no young leaves the nest to the other; the mate becomes the parent of a player that lives on and leaves when it is grown (`mate["parent_of"]`); `nests.json` format 4 (migration), protocol 15; console `nest pair`, `nest leave`.
- Balance: egg warmth now clamps the nest's worth to 0.5..1.5 (was 0.25) and a parent warms an egg in 0.25 in-game hours (was 0.5) (found by `test_family_balance`).
- Tests: `test_pair_rules` (6), `test_family_balance` (3), `test_built_nest` (+1), `test_bloodline_rules` (+1), `test_combat_rules` (+1 check), `test_save_migrations` (+1); scenario `family` (22 checks); the multiplayer test's family part (pairing on real clients, laying from a client, warming, bloodline as the egg on a client, the nest kept by the other).
- `tools/check.sh` passed in full: 474 unit tests, 52 scenarios and the multiplayer test (185 checks on the server).

## Seventeen sessions before (2026-11-14, Phase 10 task 6)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 6 done: `BloodlineRules`, `BroodService.heir_of` / `take_heir` / `_parent_dragon` (a young player is not a parent to its siblings), `BroodService.needs_of` counts its young player, `MotherService._has_own_nest`, `Session.respawn_player` lives on as the heir or ends the line (`_take_over`, `_give_up_nest`), `Session._add_player` does the same for a player saved dead, `NetPlayer.generation`, `players.json` format 4 (migration), console `bloodline`. No protocol change.
- Tests: `test_bloodline_rules` (7), `test_save_migrations` (+1); scenario `bloodline` (31 checks, two processes).
- `tools/check.sh` passed in full: 462 unit tests, 51 scenarios and the multiplayer test.

## Eighteen sessions before (2026-11-14, Phase 10 task 5)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 5 done: `BroodRules`, `BroodService` (`Session.brood`), `NestYoung`, `YoungBrain` + `YoungSenses`, `NpcDragon.KIND_YOUNG`, `BuiltNest.young` / `next_young` / `clutch_day` / `clutch_laid` / `raised`, `DragonDef.young_foods` / `egg_keep_hours` / `egg_breath_warms`, `GrowthStageDef.follows_parent` / `leaves_nest`, `MotherBrain.brood` (the mate sits on the eggs), `MateService.needs_of` from the brood, `CombatService._is_family` between NPCs of one nest, `Session.set_npc_stage`, the nest key lays at your own nest, no new nest while it holds young, `nests.json` format 3 (migration), protocol 14, console `young`.
- Tests: `test_brood_rules` (9), `test_young_brain` (8), `test_mother_brain` (+1), `test_built_nest` (+1, young in the round trips), `test_save_migrations` (+1); scenario `brood` (47 checks; also with the real renderer: screenshots `eggs`, `hatchling`).
- `tools/check.sh` passed in full except one check of the `mate` scenario (it expected the mate line to be the last of the nest report, which now ends with the laying hint); the check was corrected and `mate` passes alone: 454 unit tests, 50 scenarios and the multiplayer test.

## Nineteen sessions before (2026-11-14, Phase 10 task 4)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 4 done: `GuardianService` (shared by `MotherService` and the new `MateService`, `Session.mates`), the record `Mother` renamed `Guardian`, `MotherBrain.resident` / `fetch_now` / `move_nest`, `NpcDragon.KIND_MATE` and `mate_of` (a mate and its player cannot hurt each other), `WildDragonService.release` and mates' territories kept empty, `BuiltNest.mate`, `NestService.add` carries the mate to a new nest, courtship refused while a player has a mate, `nests.json` format 2 (migration), protocol 13, console `mate`.
- Tests: `test_mother_brain` (+3), `test_built_nest` (+1, mate in the round trips), `test_save_migrations` (+1); scenario `mate` (43 checks; the follower settled 12.5 s after the player reached home).
- `tools/check.sh` passed in full: 434 unit tests, 49 scenarios and the multiplayer test.

## Twenty sessions before (2026-11-14, Phase 10 task 3)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 3 done: the `display` action (R; `Dragon.display_anim`, `DragonAnimator.displaying`, `DragonState.FLAG2_DISPLAY`, `DragonDef.display_stamina`), `CourtshipRules`, `PartDef.gift_value`, `WildBrain` states `COURTED` and `FOLLOW` (suitor, interest, mate), `CourtshipService` (`Session.courtship`: displays, stamina, gifts on a drop, HUD lines through `NestService.tell`), `WildDragonService` keeps a follower and minds its suitor first, protocol 12, console `court`.
- Tests: `test_courtship_rules` (6), `test_wild_brain` (+6 courtship), display in `test_dragon_state` and `test_dragon_animator`; scenario `courtship_wild` (also with the real renderer: screenshots `display`, `follow`). In the scenario, with a full nest (worth 100 %) it took 12 displays and a horn in all, of which 10 were made before the nest existed (stuck at 30 %); the follower caught up over 250 m in 19 s.
- Changed on the way: the displays' fade counts per meeting (it starts afresh when the wild dragon gives up and goes home); before that, displays made without a nest spoiled later ones (26 displays to win it).
- `tools/check.sh` passed in full: 429 unit tests, 48 scenarios and the multiplayer test.

## Twenty-one sessions before (2026-11-14, Phase 10 task 2)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 2 done: `ThingDef` + `content/things/` (dry grass, stick), `FoodItem.thing` (a plain "thing" kind; not renamed), `ThingMesh`, `FloraDef.gives`, `ThingHarvest`, `CombatService.knock_off` (a claw strike at a plant knocks a thing off), `NestDef.materials` for the four species, `NestRules.comfort` / `nest_quality` / `inside_ring`, `BuiltNest.take` / `comfort` / `worth`, `NestService.take_in` (on a drop) and the nest status report, `NestModel` draws the materials, protocol 11, console `nest give`, `nest status`, `thing`.
- Tests: `test_nest_materials` (10), scenario `nest_materials` (also with the real renderer: screenshots `bare`, `full`).
- `tools/check.sh` passed in full: 416 unit tests, 47 scenarios and the multiplayer test.

## Twenty-two sessions before (2026-11-14, Phase 10 task 1)

- No play-test feedback had been given, so nothing was changed for Phases 1–9.
- Phase 10 started: design note `docs/design/nesting.md` (seven tasks: suitability and building, materials, courtship with a wild dragon, the mate, eggs and young, bloodline, players and balance).
- Task 1 done: `NestDef` + `content/nests/`, `NestSurvey`, `NestRules`, `BuiltNest`, `NestService` (`Session.nesting`), the `nest` key (N) and its HUD report, built nests drawn, `nests.json`, protocol 10, console `nest check|build|list|remove|spot`, `GrowthStageDef.can_nest`.
- Found and fixed on the way: with the terrain's memory stream, a dug area lost full detail after a 340 m round trip and the dragon froze there (real renderer too). The terrain now uses the add-on's full load mode (`World._ready`); new scenario `dig_return`.
- Tests: 398 unit tests, 45 scenarios and the multiplayer test pass. `tools/check.sh` was run once in full after the terrain change: everything passed but `dig_return` (its own walking check was too strict) and `save_reload` (two checks that expected a far area to be uneditable); both scenarios were corrected and pass, together with `dig` and `nest_build`, run singly afterwards (the full check was not run a second time: it took 35 minutes with the game open beside it).

## Previous sessions (2026-11-14)

- Phase 9 task 7: scenarios `chased` and `fight`, multiplayer checks for the mother's fight, a wild dragon and a torn part, `test_npc_balance`; tuning (`WildBrain.CHASE_PACE` 0.9, no NPC shots at a dragon in the air or in reach, `StrikeTurn.PAUSE` 1.2 s, `AggressionRules.BIGGER` 1.4).
- Phase 9 task 6: `PartDef` + `content/parts/`, `DragonDef.parts`, `PartRules`, `FoodItem.parts` / `part` / `part_of`, `CombatService._tear_part`, `PartMesh`, claws on every dragon and the stripped body, entities save format 3, protocol 9, console `parts` and `part`.
- Phase 9 task 5: eggs are prey; a killed egg leaves a broken shell; `AggressionRules.guards_against`; `MotherBrain` state `FIGHT`; shared `NpcFight`, `FoeView`, `StrikeTurn`; nest peace narrowed to the young and the mother; predators slow down close to their target; egg health 0.3.
- Phase 9 task 4: `AggressionRules`; `WildBrain` states `WARN`, `ATTACK`, `FLEE`; the foe senses; NPC breath and shots through `AbilityService`; `DragonDef.flee_health`, `warn_seconds`; console `wild calm`, `wild fierce`.
- Phase 9 task 3: hunger and thirst clocks and the states `HUNT`, `EAT`, `TO_WATER`, `DRINK`; `CombatService.npc_claw` / `npc_bite`; family protects both ways; console `wild hungry`, `wild thirsty`.
- Phase 9 task 2: `Territory`, `Territories` (from the seed), `WildBrain` + `WildSenses` (rest, patrol, return), `WildDragonService` + `WildDragon` (`Session.wild`), console `wild`, `Scenario.wants_wild()`.
- Phase 9 task 1: design note, dragons hurt dragons (`NpcDragon`, `CombatService.hurt_dragon`, `pvp` ratio, the mother can be killed, console `npc`, scenario `dragon_combat`).

## Known issues / open questions

- Sound (tasks 1–3): Nobody has listened to them: the recipes were judged by their numbers only. Eating and drinking share the chomp. In the `sounds` scenario digging was on only a few ticks in 3 s (the dig target comes and goes as the hole's collision is rebuilt); the crunch repeats at most every 0.35 s. Each dragon on a machine with a screen carries four 3D players (fine for tens of dragons; not measured with many).
- Music (task 4): nobody has listened to it; the instruments and moods were judged by numbers only. Danger is known on the listener's machine only from its own dragon's health, a hurt, or a growl heard (a wild dragon chasing without growling, or the mother attacking, counts only once it hurts); an animal biting counts too. The danger piece starts a moment after the hurt, with no sting. Notes are one recipe each played at another pitch (a high note is shorter). No music in the menus. The pause menu stops new notes but the drone keeps sounding.
- Ambience (task 3): heard from the camera, so the free camera hears where it is, not where the dragon is. The water sound uses the terrain formula: a dug pond or water in a cave is silent, and the sea is heard the same through a cliff. Caves are found by the formula's surface (a cave under an overhang the formula does not have is missed); no echo or reverb in caves. Wildlife is only heard, never seen, and calls do not stop near a dragon or fire. Rain and weather do not exist. The loops (4–6 s) add to the bake at game start.

- Upgrades: the per-rank amounts are first guesses, checked only against the balance test (a juvenile with every rank stays under 75 % of a plain adult's fight power). Buying from a real client is checked by the multiplayer test; the screen on a client was not looked at. Upgrades change no speeds and nothing on screen (a tougher dragon looks the same). A much-levelled line's heir that grows to an adolescent can, with its points on hide and claws, out-fight a plain adult (accepted).
- Levelling: the XP numbers are tuned by a model of a typical life only (`BalanceTable.life_xp`: drain × 1.3, deer for all food after the mother, 30 XP per stage reached), not by play. The balance table uses the fire dragon by default and scale-1 animals; upgrades and difficulty ratios are not in it. Kills by burning count only for animals (a dragon burnt to death gives its killer no XP). There is no sound or effect on a new level, only the HUD line.

- Pairs of players: a pair has no NPC mate and cannot take one; nothing shows which players are free to pair or that two players are a pair (only the nest report and the HUD lines). Two players of one pair may pair again with their own young that grew up (the game does not stop it). The display to another player is the same rearing call as to a wild dragon. Pairing was tried by bots on one machine, not by two people.
- Bloodline: the line ends only with no egg or young of the player's own nest; siblings that grew up and left do not count. The player's body is left where it died, and the heir's NPC simply vanishes (no hatch or swap effect). The generation is shown only by the HUD line at a death and the `bloodline` command. A parent mate that leaves when its young player is grown simply vanishes. On a client: checked by the multiplayer test (living on as the egg).

- Eggs and young: out of the game (no player within 900 m of the nest) nothing happens to them: eggs neither cool nor hatch, young neither grow nor hunger. Young have no thirst and do not hunt; they stand on the ground under a heaped bed (a hatchling in a full nest is half hidden in it, `out/brood_hatchling.png`) and walk through the mate and each other. Only the players of the nest and its mate warm eggs. Hatching takes 2.4 in-game hours (the Phase 8 egg stage); alone an egg keeps warm 0.5–1.5 hours (fire) by the nest's worth. A young dragon taken out and brought back starts at its egg spot in the nest, also a juvenile that was following its player. The cold warning and the deaths are HUD lines only (no sound, no sign on the egg). On a client: laying and warming checked by the multiplayer test; clients see the young as NPC dragons and the counts in the nest report. At high time scales the mate's flights (real seconds) fall behind the young's hunger (`family`: at time scale 6 a hatchling came near starving).

- The mate: it settles only on the ground within 20 m of the nest (a follower that cannot reach a dug burrow nest would not settle; `mate settle` does it at once). It fights any dragon within 25 m of the nest, also a visiting friend, without warning (as the mother). It has no hunger and does not hunt for itself; it fetches food when the nest has hatched young (or when asked), and while it is out its eggs are alone. It is out of the game with nobody within 900 m, and nothing happens to it there. A new nest far away: it walks or flies there from the old one. When it settles or comes back into the game, the wild dragon's net id changes (clients see one dragon vanish and another appear in its place). An NPC mate was not tried with a client (the multiplayer test covers a pair of players and the mother as guardians).

- Courtship: the display rears the body about its middle, so the hind feet may lift a little off the ground (`out/courtship_wild_display.png`). A dragon that accepted you but has not yet settled at your nest is not saved: quitting before you bring it home loses it. Far from its lair it does not fight back against a dragon that strikes it. A display in the air does nothing; the call has no sound. Gifts must land within 5 m of its mouth; nothing shows where. Any number of wild dragons may follow one player. The interest numbers are first guesses tuned by no one.

- Nest materials: nothing in the world shows which plants give dry grass or sticks, or how many are left; a bare plant only says so when struck. Things knocked off fall in a heap at the plant. Horns in the nest are thin pale spikes, hard to see from afar. Comfort is used by nothing yet (tasks 3 and 5). Any dragon may add to any nest; nothing is ever taken out, worn or stolen. Things lying on the ground never go away (like loose parts). Clients see knocked-off things only through the item sync (not tried by hand on a client).

- In a dug hollow the camera is squeezed between the walls (`out/nest_build_built.png`): a burrow nest is hard to look at. The nest's bed follows the round floor of a dug hole and looks like a mound there.
- Built nests: a nest does nothing yet beyond existing (tasks 2 to 6). Digging under or beside a nest does not move or remove it (its drawn pieces stay where the floor was). The quality is measured once, when it is built; changing the place afterwards (digging it open) does not change it. Anyone may dig into another player's nest. The report is plain text at the top left, in English, with raw temperature numbers.
- The four species' nest wishes are first guesses, tuned by no one: fire and water need no digging at all, ice needs 45 % enclosure (not tried by hand on real snow land: natural clefts may or may not be enough), earth needs a hollow about 6 m deep. Natural caves were not surveyed.
- `nest spot` digs a 7 m wide, 9 m deep shaft for earth and ice dragons; a hatchling could not get out of such a hole (matters from task 5).
- Terrain full load mode (replacing the memory stream) was checked by `dig_return`, `dig`, `save_reload` and the multiplayer test only; memory use with very many edits and the dedicated server over a long game were not measured.

- Dragon parts: which part a bite takes depends only on where the teeth are over the ground (no sign on screen); a loose part in reach is always picked up before another is torn off; parts are small and unnamed in the world; NPC dragons take none; a body that rots or is eaten up takes its remaining parts with it; loose parts never go away (a long game could gather many); a real client tearing, carrying and dropping one is checked by the multiplayer test.
- A wild dragon's warning shows only in its stance (it comes to 15 m, faces you, snaps its jaws): no sound, no HUD sign, and the 10 s are not shown. Leaving and coming back starts a new warning.
- A wild dragon's fight was tuned from two scripted scenarios only (task 7), not by a person: claw and bite in turn 1.2 s apart, rocks 2.5 s apart from up to 30 m at a dragon on the ground out of reach of its claws (the first one flies the moment the attack begins, and is a juvenile's whole health), a breath until the bar is empty. It chases through the air at 0.9 of its flight speed, so any dragon that keeps flying over open ground gets away, an adult easily. It does not swoop at a dragon on the ground (it lands and runs in), and it stands inside the other dragon to strike. A wild earth adult that flees at 30 % health gets away from a player on foot.
- A fleeing wild dragon comes home after 6 s without the bigger dragon in sight, so one whose lair you stay at flees, comes back and flees again. One fleeing at low health heals only after 10 s unhurt.
- Wild dragons leave the young (egg, hatchling, juvenile) and the mother alone within 60 m of their own species' nest unless these struck first; away from the nest they attack them, and the mother fights back. A nest inside a wild dragon's territory was not played through over a long time.
- The mother attacks every dragon that is not family within 40 m of the nest without warning and does not flee, also with `pvp` 0 and also a visiting friend of another species; nothing shows a visitor that a nest is guarded. Her fight is the wild dragons' (untuned, task 7); she drops her food where she is when a fight begins.
- A wolf near a guarded nest mostly runs from the mother before it bites; a pack against one egg, or wolves while she is away for food, were not tried. An unguarded egg can do nothing against a wolf.
- The broken shell is not networked (as the hatched shell): a player who arrives later sees none. The pieces lie where the new egg appears (beside it).
- Wild dragons take no notice of animals (no animal attacks one: wolves go only for dragons under 1.2 m, eggs and hatchlings). They walk and fly through trees, rocks and other dragons, as the mother does.
- A wild dragon's hunt has no swoop or pounce animation; it eats a deer in ~2.5 s and drinks in ~3 s (the players' rates), which is easy to miss. It does not hunt fish, carry food home or guard its kill; its hunger and thirst are not saved or kept when it is taken out and brought back. A dragon whose lair has no water within 600 m never drinks.
- An NPC's claw hurts every dragon in its arc (a player standing between a wild dragon and its deer is hit). An animal that runs into water deeper than 0.8 m is left alone, and the hunt waits 2 in-game hours.
- A wild dragon that cannot get its mouth to a body (very steep ground) gives up after 30 s and leaves it.
- A wild dragon appears standing at its lair (600 m from the nearest player) and vanishes at 900 m, in plain sight in open land; brought back it is fresh (full health, the same first rest). A lair is not marked by anything in the world.
- Killed wild dragons are remembered for the run only (a restart brings them back). At high time scales their rests shrink but their flights do not (as the mother's trips).
- On a real client a wild dragon was checked by numbers only (seen, in the right place, the client's health goes down, the body and a torn part are seen): nobody has watched its breath, rocks or warning there. The mother's fight was checked on the server and by the foe vanishing for a client; its body was out of item range of both bots.

- Corpses do not look different while they rot; a rotting corpse just vanishes at its time.
- Every death (except an egg's) leaves a dead dragon at the spot; a player dying often leaves many. A dead dragon has no collision (walked through) and is drawn whole while it shrinks as eaten.
- An eaten-bare berry bush still shows its berries.
- Animals ignore caves, trees, rocks and each other; they walk through dragons. Dropped things appear on the ground at once (no fall).
- Clinging puts the dragon reared up next to the trunk, not on it; it can cling at any height up to the trunk height.
- Animals near the host are drawn from the server's records; on a client 120 ms behind. Held animals and carried corpses hang at the mouth (no proper jaw attachment).
- Plants eaten bare are full again after a restart (not saved); animals are not saved (they respawn round players).
- Animals cost ~2–4 µs per tick each on the server (performance pass); the 400-animal cap is ~1–1.5 ms per tick.

- No person has played Phase 1 or Phase 2 yet: all feel (speeds, turning, glide, camera) and looks were judged from tests and screenshots only. Jitter cannot be seen in screenshots.
- The HUD shows vitals only, not speed, height or mode (`dragon` in the console shows them).
- Debug commands typed on a client mostly say "server only" (vitals, food, kill, settings changes); only the host or singleplayer can use them, and they act on the host's own dragon.
- Feet are not pinned to the ground (they slide a little, and the body does not tilt on slopes).
- Only the torso collides: neck, tail and wings pass through cliffs, cave walls and each other. Trees and rocks have no collision at all yet.
- Folded wings are a simple shape (scaled down, membranes do not pleat).
- An egg has nothing to do but rock. The shell halves are not networked: a player who arrives after the hatch sees none.
- Growth stages change size in steps (four times in a life), not smoothly. A hatchling's head is only a little bigger relative to its body. Only the host can use `grow` and `egg`.
- A client sees its own rock a round trip late. Breath hits reach through walls and terrain (no line-of-sight test), and the puffs pass through terrain.
- The breath is drawn from the head, aimed where the player looks (limited to how far the neck turns).
- New flora (fire peppers, frost berries, crystal outcrops) moved where plants stand in existing worlds (plants are recomputed from the seed; harmless, nothing about plants is saved).
- An eaten-bare fire pepper or frost berry bush still shows its fruit (as berry bushes); crystal outcrops always show their crystals.
- Push and slow on another player are only tested in unit tests (the mp test checks fire's burn between players).
- A burnt bush still shows its berries (as an eaten one).
- The species is chosen on the command line only (`--dragon=`); a saved player does not remember it, so loading a save with another `--dragon` changes species.
- No splash, no underwater look, camera can go under water. Water in dug holes is not swum in (water comes from the terrain formula).
- No landing or take-off animation; landing fast just slides to a stop (hard landings do cost health now).
- Worst frame during fast flight is 13–16 ms, over the 8 ms target set in Phase 0 (60 fps holds; 0 frames over 16.6 ms). The performance pass found these frames engine-side (terrain meshes arriving) and accepted them.
- Tiny dark specks and thin lines are visible on the terrain in screenshots; cause not found (possibly gaps between mesh cells).
- Caves are lit by ambient light like the outdoors; they should be dark (needs a design choice).
- Biome borders in the colour map are soft (32 m texels); thin beaches can look blurred.
- Networking was only tested with all processes on one machine (no real latency or packet loss), and only headless: nobody has looked at another player's dragon on screen yet.
- Other players are seen about 150 ms + network delay late; dragons do not collide with each other.
- No player names above dragons, no chat, no list of who is online (only the `players` debug command).
- Pause menu: the time menu cannot be clicked while it is open (the dimmed screen covers it); the "Saved" line also shows after a save from the menu or console. A client's pause menu (*Leave game*, greyed *Save*) was not looked at on screen; only the host was.
- Options: the window, vsync and quality were set by the scenario only with the window kept at 1280 × 720 (fullscreen, borderless and other sizes not looked at). The Options panel is about 650 px tall: on a window under ~700 px high it does not fit (no scroll). View distance does not change which dragons and animals are sent (server ranges).
- When the server goes away, refuses a client or cannot be reached, the client comes back to the start menu with the reason. While leaving, the voxel add-on prints a few harmless "Condition !is_inside_tree()" errors (mesh updates arriving for the terrain being freed). The menu has no list of games on the network (type the address).
- The server trusts a client's moves within speed limits; flapping while exhausted is checked, running while exhausted is not.
- A dedicated server loads no voxels at all now (terrain checks are computed). Anything it will simulate itself (fauna, NPC dragons) needs that in mind (DECISIONS, Phase 5 findings).
- `tp` from a client is honoured without any permission check.
- `tools/screenshot.sh` opens a real window on the desktop for a while (no Xvfb installed); `flythrough` takes about 80 s.
- Dig key default (`E`) is an assumption; confirm with owner (Phase 4 checklist).
- Aiming (digging, eating) is at the screen centre, now marked by a small dot.
- Water does not flow into dug holes; the water plane can show inside tunnels dug below sea level (y = 0).
- Far terrain (coarse detail) does not show edits until the area has been seen up close in this run.
- Ctrl+C or killing a dedicated server loses up to one minute (autosave); type `quit` in its terminal instead.
- Rock and soil dig the same (no materials or hardness), and sound the same.
- Dug tunnels are bumpy (overlapping spheres); not yet play-tested whether the dragon gets stuck.
- Saves are by player name; two players with the same name share one saved place (and vitals).
- Every death starts a new egg in the nest (offspring come in Phase 10). The server does not check that a dead remote dragon stays still.
- Nests are not changed by digging (a nest over a dug hole floats) and have no collision. Nests of species with no home biome within 3 km fall back to the spawn point. Siblings' places count dragons standing in the nest, so a returning player may lie on a hatchling.
- NPC dragons show nothing when hit (no flash, no burn or frost tint, no health bar; `npc` in the console shows health) and die without an animation: the node is swapped for the body in one tick; one killed in the air leaves its body on the ground below at once.
- Dragons still do not collide with each other: to bite or claw one you may stand inside it. A bite on a dragon is aimed by standing in front of it, not by the camera.
- Animals are still bitten from the lowered mouth only (an animal standing well above the dragon on a steep slope is out of reach); only dragons get the raised head.
- A rock passes through a dragon its shooter may not hurt (PvP off, a mother and her young), and a rock whose shooter left the game while it flew hurts no dragon.
- The orphan time of a nest is not saved (a restart brings a new mother).
- The mother walks and flies through trees, rocks and other dragons (as animals do). Her flight is simple (no gliding, no banking into the landing); she may land a few metres short and walk the rest. She is not saved: after a load she flies in again and her trip clock starts due.
- A mother is tied to the species, not to a player: she stays while any player of the species is young, and brings one lump for all of them to the one nest. A young dragon far from the nest (a juvenile that flew off) is still counted.
- A hatchling still gets ability energy from its mother's meat that it cannot use (its bar is always full); harmless since task 5 (it no longer slows the eating).
- The mother (and a mate) fetch by hunger since the Phase 13 balance pass (after a new young one's first meal, only when one has room for half its share); with two young of different hunger, the hungrier one sets the pace and the other may get more than it needs. Nothing makes a young dragon drink: a player who forgets the water dies of thirst in the nest.
- In the multiplayer test the mother and stages are checked from the server and two headless bots; nobody has watched a mother on a client's screen yet.
- At high time scales the mother's 3-hour clock runs fast but her flights do not: she is away most of the time (hunger does not speed up with the time scale either).
- A dragon teleported into the air spends a tick in ground mode first (stale `is_on_floor()`); harmless.
