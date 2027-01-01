# Roadmap

Every phase ends with: tests green, play-test checklist done by the owner, docs updated, committed.
Write `docs/design/<system>.md` at the start of each phase. Tick boxes as tasks complete.

Status: ⬜ not started · 🟨 in progress · ✅ done

---

## ✅ Phase 0 — Foundations and risk spikes

- [x] git repo, `.gitignore`, `CLAUDE.md`, tracking docs
- [x] Install Godot; pin version in `DECISIONS.md`
- [x] Godot project skeleton and folder layout
- [x] GUT installed; `tools/test.sh` runs a sample test headless
- [x] Scenario harness: `-- --scenario=<name>`, JSON result, exit code; `tools/run_scenario.sh`
- [x] Screenshot harness: `tools/screenshot.sh`
- [x] Debug console stub
- [x] Install `godot_voxel`; pin version
- [x] Spike (a): LOD smooth terrain at flying view distance; record frame time
- [x] Spike (b): runtime dig + collision update
- [x] Spike (c): terrain collision on a headless server
- [x] Spike (d): dig-op replication between two peers
- [x] Decision gate recorded in `DECISIONS.md` (fallback: non-LOD terrain + far heightmap mesh)

**Exit:** sample test passes headless; `smoke` scenario exits 0; a screenshot PNG is produced; four spike results written down.

## 🟨 Phase 1 — World generation (tasks done; owner play-test pending)

- [x] Seeded noise terrain: mountains, valleys, 3D-noise caves
- [x] Sea level, lakes, water surface
- [x] Biomes from temperature/moisture maps (forest, plains, desert, snow peaks, volcanic, swamp, coast) with colour and height shaping
- [x] Flora scatter (trees, bushes, rocks): instanced, deterministic per chunk
- [x] Day/night cycle, simple sky and fog
- [x] Fly-through performance scenario with budget

**Play-test:** free-fly camera across several biomes; check caves exist and the frame rate holds. Checklist in `docs/PLAYTEST.md`.

## 🟨 Phase 2 — Dragon controller (tasks done; owner play-test pending)

- [x] Procedural low-poly dragon mesh + skeleton
- [x] Procedural animation: walk, wing flap, glide, tail
- [x] WASD movement, 3rd-person camera
- [x] Head-only look when standing still
- [x] Hold Space to flap, release to glide until landing (stamina hook stubbed)
- [x] Swimming basics
- [x] All inputs as InputMap actions

**Play-test:** walk, take off, glide down a mountain, land, look around while standing. Checklist in `docs/PLAYTEST.md`.

## 🟨 Phase 3 — Networking core (tasks done; owner play-test pending)

- [x] Server / client / host startup paths; singleplayer uses local server
- [x] Headless dedicated server mode
- [x] Player spawn, movement prediction and sync
- [x] Range-based replication, join/leave, late join
- [x] `tools/run_mp_test.sh` (1 server + 2 bot clients)

**Play-test:** host a game, join from a second instance, fly around each other. Checklist in `docs/PLAYTEST.md`.

## 🟨 Phase 4 — Digging and terrain persistence (tasks done; owner play-test pending)

- [x] Hold-to-dig with digging power; server-validated edit ops
- [x] Edit replication and late-join catch-up
- [x] Dig feedback (debris/particles)
- [x] World save folder format (versioned): seed, settings, time, players, entities, terrain edits
- [x] Save and reload edited chunks

**Play-test:** dig a tunnel and chamber, quit, reload, check it is still there; second player sees it.

## 🟨 Phase 5 — Survival vitals (tasks done; owner play-test pending)

- [x] Generic stat system: health, hunger, thirst, stamina, ability energy
- [x] HUD bars
- [x] Drinking, eating placeholder food, starvation/dehydration damage
- [x] Stamina cost for flying and fighting
- [x] Death and respawn stub
- [x] Per-save difficulty ratios (hunger, thirst, damage taken/dealt, dig power, growth speed)
- [x] Creative mode (no death, no drain)

**Play-test:** starve, drink, exhaust stamina in flight; confirm creative mode is safe.

## 🟨 Phase 6 — Content framework, flora and fauna (tasks done; owner play-test pending)

- [x] `ContentRegistry` and resource types; `docs/ADDING_CONTENT.md`
- [x] Edible plants and food items
- [x] Fauna AI: grazers, fleeing prey, small predators, fish
- [x] Server-side spawning per biome; distance-based simulation throttling
- [x] Mouse 1 bite/hold: grab animals, carry items, hold onto trees
- [x] Mouse 2 claw strike
- [x] Corpses and eating them

**Play-test:** hunt an animal, carry it home, eat it.

## 🟨 Phase 7 — Dragon types and abilities (tasks done; owner play-test pending)

- [x] Fire, Water, Ice, Earth species as data (stats, colours, model variation, preferred biome)
- [x] `Q` ability (roadmap said `F`; `F` is eat) draining the ability bar: fire breath, water jet, frost breath, rock spit / dig boost
- [x] Ability effects on fauna, dragons and environment
- [x] Recharge from type-specific fauna/flora
- [x] Recharge from body parts of same-type dragons

**Play-test:** each type uses its ability, empties the bar, recharges with the right food.

## 🟨 Phase 8 — Life cycle (tasks done; owner play-test pending)

Design note: `docs/design/life_cycle.md`.

- [x] Growth stages by in-game day with size/stat/ability scaling (task 1)
- [x] Egg stage (limited control) and hatching (task 2)
- [x] New-game flow: pick type → egg in a suitable generated nest; death → new egg (task 3)
- [x] Mother NPC: guards nest, brings food on a schedule, stops at maturity (task 4)
- [x] Life scenario at accelerated time, multiplayer test, balance (task 5)

**Play-test:** play from egg to juvenile at accelerated time; survive on mother's food.

## 🟨 Phase 9 — NPC dragons (tasks done; owner play-test pending; design note `docs/design/npc_dragons.md`)

- [x] Dragons hurt dragons: bite, claw and abilities on players' and NPC dragons, NPC health and death, `pvp` ratio (task 1)
- [x] Wild dragons of all types and ages; territories; flight AI (task 2)
- [x] Hunting and eating: hunger and thirst clocks, hunts, meals of corpses, drinking; shared NPC bite and claw (task 3)
- [x] Aggression scaled by size difference: warn, attack, flee, fight back, NPC ability use, chase limits (task 4)
- [x] Dangers at the nest: predators of eggs and hatchlings, the mother fights, broken shells of a killed egg (task 5)
- [x] Harvestable dragon parts: horns, claws and scales torn off a dead dragon, carried, dropped, saved (task 6)
- [x] Scenarios `chased` and `fight`, multiplayer test, balance test, dragon-vs-dragon combat tuning (task 7)

**Play-test:** get chased as a juvenile; win a fight as an adult. Checklists in `docs/PLAYTEST.md`.

## 🟨 Phase 10 — Nests, courtship, offspring (tasks done; owner play-test pending; design note `docs/design/nesting.md`)

- [x] Nest building with per-species suitability: biome, temperature, enclosure, depth, water; the `nest` key and report; saved and networked (task 1)
- [x] Nest materials and comfort: dry grass and sticks knocked off plants, dragon parts, taken in when dropped in the ring, the nest drawn fuller (task 2)
- [x] Courtship with a wild dragon: display, gifts, interest scaled by the nest (task 3)
- [x] The mate: guardian of the player's nest, guards and feeds, saved (task 4)
- [x] Egg laying, incubation, young with type-specific diets (task 5)
- [x] Bloodline: continue as offspring on death, else a new egg; generations (task 6)
- [x] Courtship between players, multiplayer test, scenarios, balance (task 7)

**Play-test:** build a valid nest, court, raise a hatchling, die and continue as it.

## 🟨 Phase 11 — Levelling (tasks done; owner play-test pending; design note `docs/design/levelling.md`)

- [x] XP sources: eating, hunting, surviving days, raising young; levels, the HUD bar, saved (task 1)
- [x] Upgrades as data: ability, health, stamina, dig power, melee damage, hunger/thirst drain (task 2)
- [x] Upgrade screen (task 3)
- [x] Bloodline inheritance, multiplayer test, balance (task 4)

**Play-test:** earn a level, spend points, feel the difference.

## 🟨 Phase 12 — Menus, saves, options (tasks done; owner play-test pending; design note `docs/design/menus.md`)

- [x] Start menu: new game (seed, type, mode, difficulty), load, delete saves (task 1)
- [x] Host and join from the menu, back to the menu when a server goes away (task 2)
- [x] Pause menu, autosave (task 3)
- [x] Options: audio volume per bus, video (resolution, window mode, vsync, view distance, quality) (task 4)
- [x] Key rebinding, the whole-way scenario (task 5)

**Play-test:** full flow from launch to in-game and back; rebind a key; delete a save.

## 🟨 Phase 13 — Polish and release build (tasks done; owner play-test pending; design note `docs/design/polish.md`)

- [x] Sound engine (sounds made in code) and the dragon's body sounds (task 1)
- [x] Server sound cues and the other effects: hits, animals, abilities, warnings, level up, menus (task 2)
- [x] Ambience: wind, water, birds and insects, caves (task 3)
- [x] Music, generated in code (task 4)
- [x] Performance pass against budgets (task 5)
- [x] Balance pass (task 6)
- [x] Linux and Windows exports; dedicated-server start script (task 7)

**Play-test:** a whole life with the sound on; a hosted game from the Windows build joined from Linux; a dedicated server started from the release folder.

---

## 🟨 Phase 14 — Home marker and hunt sense (tasks done; owner play-test pending; design note `docs/design/hunting.md`)

Play-tester requests: a subtle way back to the nest, and a way to spot animals to hunt.

- [x] Home marker on the HUD: the way back to your nest (task 1)
- [x] Hunt sense (H): animals and wild dragons in range glow for a few seconds (task 2)
- [x] Keen senses upgrade: a longer, further-reaching hunt sense (task 3)
- [x] Hunting XP: a kill of a marked animal pays double (task 4)

**Play-test:** fly far from the nest and find the way back by the marker; hunt with the sense; buy Keen senses.

---

## Castles, humans and horses (Phases 15–22)

Owner request (2026-11-16): human castles with foot soldiers, archers, catapults and knights; wild and tame horses; raids on a nest near a castle every few days (more humans at higher level) until every human at the castle is dead; survivors repopulate; later, play as a human. Umbrella design note: `docs/design/castles.md` (each phase writes its own note when it starts).

## 🟨 Phase 15 — Castles in the world (tasks done; owner play-test pending; design note `docs/design/castles.md`)

- [x] `CastleSites`: hashed 2.5 km cells, site checks (biome, flat, clear of nests and lairs), cached on every machine (task 1)
- [x] `CastleDef` content and a layout builder: keep, curtain walls, towers, gate, courtyard (task 2)
- [x] Procedural flat-shaded meshes, box collision, rubble variants; built by draw range; flora skips footprints (task 3)
- [x] Console `castles`, `tpcastle`, `castle info`; scenario `castle`; wiki page (task 4)

**Play-test:** fly to a castle; it sits well on the ground, you can land on the walls; the frame rate holds.

## 🟨 Phase 16 — Humans on foot (tasks done; owner play-test pending; design note `docs/design/humans.md`)

- [x] `HumanDef` content (footman, archer stub); biped body plan; walk and attack swings (task 1)
- [x] `HumanBrain`: patrol, spot a dragon (by size), raise the alarm, melee, flee at low morale (task 2)
- [x] Garrison counts per castle; spawn and despawn near players; live cap (task 3)
- [x] `castles.json` save kind (garrisons) and castle state sync; multiplayer test (task 4)
- [x] Humans die into corpses (food, XP); scenario `garrison`; wiki page (task 5)

**Play-test:** land in a courtyard; the guards gather and attack; kill some, leave, come back: the dead stay dead.

## 🟨 Phase 17 — Archers and catapults (tasks done; owner play-test pending; design note `docs/design/siege.md`)

- [x] Projectiles with a non-dragon owner; `arrow` and `catapult_stone` abilities; arrow mesh (task 1)
- [x] Archer aim: lead and lob, spread with distance, from walls and towers (task 2)
- [x] Catapults: crewed siege objects, slow heavy splash; kill the crew or break it (task 3)
- [x] Scenario `siege`; balance; wiki (task 4)

**Play-test:** circle a castle: arrows can be dodged by flying fast, stones hurt; kill a catapult crew.

## 🟨 Phase 18 — Horses (tasks done; owner play-test pending; design note `docs/design/horses.md`)

- [x] Wild horse herds: horse body (long legs, mane), plains habitats (task 1)
- [x] Tame horses at castle stables, part of the garrison (task 2)
- [x] Mounted humans: rider and horse pair; rider dies → horse goes wild; horse dies → rider on foot (task 3)
- [x] Mounted footmen and archers in the garrison; scenario `cavalry`; wiki (task 4)

**Play-test:** hunt a wild horse; riders chase you across a plain; kill a rider and watch the horse run off.

## 🟨 Phase 19 — Knights (tasks done; owner play-test pending; design note `docs/design/humans.md` addendum)

- [x] `knight` content: high health, armour and breath-resist ratios, plate, shield and lance (task 1)
- [x] Mounted lance charge and re-charge; shield blocks from the front; sword on foot (task 2)
- [x] A few per castle, regrow last; scenario `knight`; balance; wiki (task 3)

**Play-test:** an adult beats a knight with real effort; a juvenile should flee.

## 🟨 Phase 20 — Breaking castles and regrowth (tasks done; owner play-test pending; design note `docs/design/castles.md` addendum)

- [x] Segment health: breath, claws, rock spit and stones break walls into rubble; humans on a fallen section fall (task 1)
- [x] Segment state sync and save in `castles.json` with a migration (task 2)
- [x] Cleared castle: every human dead → a ruin for good, XP and a message (task 3)
- [x] Regrowth (one a day per surviving group, knights last); console `castle regrow`; scenario `castle_clear`; wiki (task 4)

**Play-test:** knock down a wall; clear a castle; leave one alive at another and see it fill up over days.

## 🟨 Phase 21 — Raids on the nest (tasks done; owner play-test pending; design note `docs/design/raids.md`)

- [x] `RaidRules`: eligibility, next raid time from the seed, group size from level, difficulty and garrison (task 1)
- [x] Raid timer per castle and nest, saved; warning: horn, HUD line, home-marker hint (task 2)
- [x] Raid march and attack on eggs, young, mate and player; survivors go home (task 3)
- [x] Off-screen raid resolution when no player is near the nest (task 4)
- [x] Console `raid now`, `raid info`, `raid off/on`; scenarios `raid`, `raid_offline`; multiplayer test; balance; wiki (task 5)

**Play-test:** nest near a castle: a raid comes in a few days, bigger at a higher level; clear the castle and the raids stop.

## 🟨 Phase 22 — Play as a human (tasks done; owner play-test pending; design note `docs/design/human_player.md`; several sessions, in parts)

- [x] Part A: body refactor — a player holds a `Dragon` or a `HumanBody`; spawn, snapshot, move check, combat and HUD through the body; no gameplay change (task 1)
- [x] Part B: the human player — walk, run, jump, swim, stamina; camera and controls; start menu "Play as"; respawn at a friendly castle; save migration (task 2)
- [x] Part C: weapons as data — sword, spear, bow, crossbow; swing, block, draw; weapon switch (task 3)
- [x] Part D: riding — mount and dismount tame horses; mounted weapons (task 4)
- [x] Part E: humans vs dragons in multiplayer; balance; wiki (task 5)

**Play-test:** start as a human, ride a horse, shoot a dragon with a bow; a friend plays the dragon.

## Farms, roads and the human economy (Phases 23–28)

Owner request (2026-11-19): farms near castles (close enough for the castle to come and fight for them), roads between castles and farms that people travel, farm animals (cows milked, chickens lay eggs, pigs, sheep, goats) and crops a dragon can eat, farmers ploughing, planting, watering and harvesting, and a store per farm as the seed of a human economy. Owner choices: farms regrow a castle's garrison; every elemental attack damages every building; a dragon eats animals and crops and raids the store. Umbrella design note: `docs/design/farms.md`. The economy itself (coin, trade, building, barracks) is an outline in the backlog.

## 🟨 Phase 23 — Farm sites and buildings (tasks done; owner play-test pending; design note `docs/design/farms.md`)

- [x] `FarmSites`: 1–3 farms per castle 150–350 m out, site checks, cached on every machine (task 1)
- [x] `FarmDef` content (farm, dairy, grain) and `FarmLayout`: yard, house, barn, well, pens, field plots on the slope (task 2)
- [x] Wooden flat-shaded meshes, box collision, built by draw range; flora skips yards and fields (task 3)
- [x] Console `farms`, `tpfarm`, `farm info`; scenario `farm`; wiki (task 4)

**Play-test:** fly from a castle to its farms; they sit well on the ground, fields follow the slope; the frame rate holds.

## 🟨 Phase 24 — Roads (tasks done; owner play-test pending; design note `docs/design/farms.md`)

- [x] `RoadNet`: castle ↔ its farms, castle ↔ neighbour castles within 4 km (relative neighbourhood graph); seeded, from either end (task 1)
- [x] `RoadRoute`: A* over the terrain shape (slope cost, no deep water, gates open), smoothing, cache on a worker (task 2)
- [x] Ribbon meshes by draw range; flora skips roads; strips over dug ground hidden (task 3)
- [x] `RoadFollow` for humans (road speed ratio); console `roads`, `tproad`; scenario `road`; wiki (task 4)

**Play-test:** follow a road from a castle to its farms and on to the next castle; it looks like a road, never climbs a cliff or runs into a lake.

## 🟨 Phase 25 — Farm animals (tasks done; owner play-test pending; design note `docs/design/farms.md`, "Phase 25")

- [x] `cow`, `pig`, `sheep` bodies and content; `chicken` with a small bird body; tame goat; meat foods (task 1)
- [x] Pen counts per farm, spawned near players, `PenBrain` in the pen; farm ground; strays and a broken fence → they go wild (task 2)
- [x] Produce as data (milk, eggs, wool; timers from the clock); console (task 3)
- [x] `farms.json` save kind (counts, produce) and farm state sync; scenario `farm_animals`; mp test; wiki (task 4)

**Play-test:** swoop on a farm and carry off a cow; chickens scatter in the coop; the dead stay dead after leaving and coming back.

## 🟨 Phase 26 — Crops and farmers (tasks done; owner play-test pending; design note `docs/design/farms.md`, "Phase 26")

- [x] `CropDef` content (wheat, barley, cabbage, carrots, turnips) and `FieldRules`: plough, sow, water, grow, ripe, spoil; off-screen advance (task 1)
- [x] Plot state saved and synced; plants drawn as a `MultiMesh` per farm and stage (task 2)
- [x] `farmer` content and `FarmerBrain`: job choice, walk, work poses, carry to the barn; milking, shearing, eggs; sleep at night (task 3)
- [x] A dragon eats a ripe plot; console `field`; scenario `crops`; perf with a farm in range; wiki (task 4)

**Play-test:** watch a farmer plough, sow, water and harvest a plot over a few days; eat a ripe wheat field.

## 🟨 Phase 27 — Farm store and broken farms (tasks done; owner play-test pending; design note `docs/design/farms.md`, "Phase 27")

- [x] `GoodDef` content kind (milk, eggs, wool, grains, vegetables, meats; edible ones name a food) (task 1)
- [x] `FarmStore` per farm: farmers fill it, capacity; saved and synced; console `store` (task 2)
- [x] Farm buildings and fences with health: `AbilityDef.wood_ratio`; every elemental ability hurts every building (checked); claws (task 3)
- [x] A broken barn: the dragon eats the store, bite by bite; scenario `farm_store`; wiki (task 4)

**Play-test:** burn a barn down with fire, freeze or wash another; eat the eggs and milk inside; the wool stays.

## ✅ Phase 28 — Defending farms, travel and regrowth

- [x] Farm alarm: farmers flee by road; the castle sends a sally party along the road and marches it home (task 1)
- [x] Farmers carry goods to the castle store by road (task 2)
- [x] Farms regrow the castle: an empty castle with farmers left gets soldiers back; farmers and herds regrow; a castle and all its farms empty is a ruin; `castles.json` migration (task 3)
- [x] Console `farm alarm`, `farm regrow`; scenarios `farm_defence`, `castle_refill`; mp test; balance; wiki (task 4)

**Play-test:** attack a farm: the castle's soldiers run down the road to fight; kill every soldier at a castle and watch new ones walk in from its farms over the days.

## The human economy (Phases 29 and 32–34)

Owner end goal (2026-11-19): an economy for the human side, where a human player builds castles, farms, barracks and more to raise soldiers against the dragons. Umbrella design note: `docs/design/economy.md` (Phase 29 planned; Phases 32–34 are its outline: trade, building, barracks; numbered 31–33 there before 2026-11-28). Phase 30 (ancient trees) was put in between by the owner on 2026-11-23, Phase 31 (dragon kin) on 2026-11-28.

## ✅ Phase 29 — Coin, prices and castle food (done 2026-11-22; design note `docs/design/economy.md`, "Phase 29")

- [x] Coin purses on every store; `GoodDef.base_price`; `PriceRules` and `StoreWants` (prices from what a store holds and wants); console `prices`, `coin` (task 1)
- [x] Castle food: soldiers eat from the castle store (`CastleFood`, `HumanDef.eats`); start stock; a hungry castle regrows and levies slower; farms brought to the clock before it eats; console `castle food` (task 2)
- [x] Castles pay their farms for loads; farms pay rent (`Rent`); coin conserved; console `farm rent` (task 3)
- [x] Castle record syncs store, coin and fed; scenario `castle_food`; mp test; balance; wiki (task 4)

**Play-test:** burn a castle's farms and watch its store run down (`castle food`) and its food prices climb (`prices`); kill a few soldiers and see it refill slower while hungry.

## ✅ Phase 30 — Ancient trees (design note `docs/design/ancient_trees.md`)

One huge, rare tree per biome, built into the terrain voxels and painted like a tree: side branches, a crown above arrow reach where any dragon can nest, a trunk humans climb slowly.

- [x] Spike: the tree as a voxel modifier (`VoxelModifierMesh` from a baked `VoxelMeshSDF`); decision gate; design note (task 1)
- [x] `AncientTreeDef` (one per biome), `AncientTreeShape` (skeleton, analytic SDF), `AncientTreeSites` (rare, from the seed); union into `terrain_sdf`; reach test; console `tree`, `tptree` (task 2)
- [x] In the world: modifiers round viewers (client and server), baked once and cached; bark and leaf painting in the terrain shader; flora, castles and farms keep clear; scenario `ancient_tree` (task 3)
- [x] Nests in the crown for every dragon type; mate, eggs and young stand on the platform; scenario `tree_nest` (task 4)
- [x] Humans climb slowly: player climb mode and NPC raiders climbing; scenarios `human_climb`, `tree_raid` (task 5)
- [x] mp check, balance (rarity, climb speed), wiki, `ADDING_CONTENT.md` (task 6)

Done 2026-11-24: end-of-phase full check (1097 unit tests, 106 scenarios, mp, export; 76 min) passed but for three, since fixed and rerun green: the wiki table (out of date), `ancient_tree` and `tree_nest` (the baked crown floor sank under the new sites; trunk top fix).

**Play-test:** `tptree crown`, build a nest up there; `garrison on`: archers below cannot hit you, raiders climb up slowly; as a human, climb a trunk.

## ✅ Phase 30b — Grown ancient trees (done 2026-11-24; full check: 1107 unit tests, 108 scenarios, mp, export, 77 min) (design note `docs/design/ancient_trees.md`, "Phase 30b")

Owner request 2026-11-24: the trees look lopsided and gappy; make them natural, leafless if need be, without costing frame rate. A tree is grown as a skeleton (trunk, buttress roots, a great fork whose crotch is the crown floor, limbs forking to the tips) and its distance field written straight into a grid the terrain uses (no mesh bake); the server samples the same grid.

- [x] Spike `spikes/tree_grow_spike.gd`: grow + grid fill 0.7–1.3 s per kind, voxels match the grid to 0.16 m, floor ray to 0.13 m, frame time unchanged (6.9 ms median with 10 trees); frame rate on the HUD (task 1)
- [x] `TreeGrower` rule class (forms: spreading, leader for the fir, bottle for the baobab, pillars for the banyan) and grid fill (worker thread, cached); `AncientTreeShape` samples the grid (sdf, floor measured from the grid, crown, trunk axis); leaves and the mesh bake go; unit tests (reach test on the measured floor) (task 2)
- [x] In the world: the layer uses the grids; bark paint everywhere, moss on up-facing wood, no leaf paint; seven kinds tuned with screenshots; perf check (task 3)
- [x] Nest, climb and raid on the new shapes (`tree_nest`, `human_climb`, `tree_raid`, `ancient_tree`, mp); wiki; full check (task 4)

## ✅ Phase 31 — Dragon kin (done 2026-11-28; full check: 1250 unit tests, 126 scenarios (two fixed and rerun green), mp, export, 85 min) (design note `docs/design/kin.md`; three parts, one session each)

Owner request 2026-11-28: every species breeds with every other; mixed young get a hybrid ability (fire + water = steam); every ability changes the world; R targets the living thing nearest the crosshair (a thin light line to it) and, held, opens a radial menu of emotes: a mating call for unknown dragons, follow/stay, home, attack hostiles (and "all") for family.

Part a — breeding and hybrids:
- [x] Any two grown dragons court and pair, whatever their species; texts; tests; `courtship_wild` courts another species (task a1)
- [x] Lineage: `DragonDef.element`, `LineageRules`; eggs take species and elements from both parents; young and mate records carry `elements` (nests migration); young use their own species' needs (task a2)
- [x] Hybrids: `HybridDef` + six hybrids and abilities; `Dragon.elements` picks the ability; tint; `spawn_dragon` carries elements (protocol 34); console `hybrid`; scenario `hybrid` (task a3)
- [x] Heirs of any species or hybrid: `dragon_kind` RPC; players save `elements` (migration); scenario `heir_hybrid`; mp check (task a4)

Part b — every ability changes the world:
- [x] Patch system: `PatchDef`, `PatchField`, `PatchService`, `PatchView`, walkable ice; hooks in `AbilityService` (task b1)
- [x] Base effects: water wets ground, waters crops, regrows bushes; frost frosts ground and freezes water; rock spit knocks plants down; scenario `world_effects` (task b2)
- [x] Hybrid effects (steam cloud, lava, lightning strikes, hail ice, mud, crystal); scenario `hybrid_effects`; wiki, `ADDING_CONTENT.md` (task b3)

Part c — targeting, emotes and orders:
- [x] R targets (action `target`), `TargetRules`, the light line `TargetLine`; scenario `target` (task c1)
- [x] Radial emote menu (hold R), `EmoteRules`, `EmoteService`; mating call courts only the target; scenario `emote` (task c2)
- [x] Family orders: follow/stay, home, attack hostiles, and for all; `OrderRules`, `HostileRules`; saved (migration); console `order`; scenarios `orders`, `orders_young`; mp check; full check (task c3)

**Play-test:** court a dragon of another species and raise a hybrid; try each ability's effect on the world; target things with R, call your mate to follow, send it home, set it on a raider.

---

## After the base game

New features follow the same loop: design note → new numbered phase here → content via `docs/ADDING_CONTENT.md`. Save formats carry a version and migrations so old worlds keep loading.

### Side branches (not phases)

- [x] **Grass** (`feature/grass`, 2026-12-26; design note `docs/design/grass.md`): forest grass drawn far out with GPU-placed blades, long grass in patches on the plains, wind sway, bending from dragons and their wing beats; `BiomeDef` grass fields, `GrassRules`, `WindField`, `GrassMap`, `GrassLayer`, console `grass`; scenario `grass`. **Play-test:** walk, run, fly low and flap over forest grass and the plains' long grass; is it dense enough, do the patches look natural, does it read as pixel grass, is the bend visible? Not merged into `staging` yet.

- [x] **Clouds** (`feature/clouds`, 2026-12-27; design note `docs/design/clouds.md`): five kinds as content (huge cumulus, rare cumulonimbus towers, stratocumulus sheets, altocumulus puffs, cirrus streaks) placed from the seed and drifting with the wind, the same on every peer; the big ones cast shadows on terrain, grass, water and plants; a white-out inside a cloud; `CloudDef`, `CloudField`, `CloudShape`, `CloudMeshes`, `CloudShadowMap`, `CloudLayer`, console `clouds`; scenario `clouds`. Then (owner requests 2026-12-27): drift 15 m/s, no pop-in (far clouds fade into the sky), cumulus humilis, congestus and fractus with domes and wind lean, and **weather** (clear, fair, cloudy, overcast, rain as content; spells from the seed, console `weather`, synced and saved; overcast deck, rain streaks and sound, wet ground; scenario `weather`). **Play-test:** look up from the ground, fly up to and into a cumulus, watch the shadows move over the land from high up, at noon and at dusk; are the cumulus big enough, is there too much or too little cloud, are the shadows dark enough? `weather overcast`, `weather rain`: does it read as an overcast or rainy day, fly up through the deck, stand in a cave mouth in the rain; `weather auto` with `timescale 50` to watch it change. Merged into `staging` 2026-12-27.
- [x] **Storms** (`feature/storms`, made from `feature/clouds`, 2026-12-27; design note `docs/design/storms.md`): a thunderstorm now and then (about one every two in-game days, world ratio `storms`), decided on the server, synced and saved: a 7 × 12 km mass of dark cloud (low shelf, towers at the front, scud) starting 10 km from a player and crossing near them at 16 m/s; inside it is dark and pours; its turbulent wind (push, gusts, bumps; ratio `storm_wind`) shoves flying dragons about, predicted on the client and allowed by the move check; lightning kills anything on the ground it hits and passes through fliers, with thunder delayed by distance; `StormDef`, `StormState`, `StormRules`, `StormWind`, `StormClouds`, `StormService`, `LightningBolt`, `LightningView`; console `storm`; scenario `storm`. **Play-test:** `storm start` and watch it come; fly into it and feel the wind; stand on the ground and wait for a bolt (`storm strike here`); listen for thunder. Depends on `feature/clouds`. Merged into `staging` 2026-12-27.
- [x] **Climbing** (`feature/climbing`, 2026-12-27, owner request; design note `docs/design/climbing.md`): a dragon climbs any steep surface (cliffs, cave walls, ancient trees, castle walls, forest trunks). Walk or fly into it holding forward to grab on; WASD crawls; flap pushes off, descend drops; it uses stamina and slips off when exhausted; tops out over a lip; perches at a trunk's top. Replaces the old bite-to-cling. `DragonClimb`, scenario `dragon_climb`. **Play-test:** checklist in `docs/PLAYTEST.md`. Merged into `staging` 2026-12-27 (PR #8).
- [x] **Attack animations** (`feature/attack-anims`, owner request 2026-12-27; design note `docs/design/attack_anims.md`): owner's picks: the attacks look stiff (bite and claw only move the head or one leg; wanted: a body lunge, wind-up and follow-through, alternating left/right claw swipes) and lack impact (wanted: a short forward lunge, hit-stop, camera shake, the target flinching). Done 2026-12-27: `AttackPose`, `ImpactRules`, `ImpactFx`, scenario `attack_anims`. **Play-test:** checklist in `docs/PLAYTEST.md`. Not merged into `staging` yet.
- [x] **RPG HUD** (`feature/rpg-hud`, owner request 2026-12-27; design `docs/design/rpg_hud.md`; done 2026-12-27, not merged): the ability as a circle that drains to show how much is left, with the dragon's own element icon (drawn in code) and its key from the InputMap. Owner's picks for the rest: an **action bar** (bottom centre: bite, claw, ability in the middle, dig, roar/display, each with its key and a cooldown sweep) and a **status effects row** (burning, frozen, wet, slowed, carrying, exhausted, with timers). Rework the vitals into this RPG layout. One session after the attack animations.
- [x] **Wildfire char, sky and medieval HUD** (`feature/wildfire-char`, owner request 2026-12-27; design notes `docs/design/abilities.md` "Grass fire, rain and charred ground", `docs/design/world.md` "Sky", `docs/design/rpg_hud.md` "Medieval style"): fire creeps through grass and reeds and between trees and grass; rain puts fires out; burnt ground turns black with the grass gone and recovers over 3 in-game days (burnt trees too); a big low-poly sun and moon (phases, stars); a medieval HUD and a scroll under the aim dot telling what R would target. `ScorchMap`, `HudStyle`, `sky.gdshader`, scenario `sky`. **Play-test:** checklist in `docs/PLAYTEST.md`. Merged into `staging` 2026-12-28 (PR #12).
- [x] **Climbing animation** (`feature/climb-anims`, owner request 2026-12-28; design note `docs/design/climbing.md`, "Look"): the climbing pose looks more realistic: feet on the surface, belly near it, legs sprawled like a lizard's, a diagonal crawl that steps the way the dragon moves (up, down, across), a side-to-side spine wave, the tail hanging along the wall or off a roof. `ClimbPose`, unit `test_climb_pose`, more `dragon_climb` screenshots. **Play-test:** checklist in `docs/PLAYTEST.md`. Merged into `staging` 2026-12-28 (PR #14).
- [x] **Big caves and cave visuals** (`feature/big-caves`, owner request 2026-12-28; design note `docs/design/caves.md`): Minecraft-like caves (cheese caverns 20–60 m with pillars, wide spaghetti tunnels, thin noodle passages, entrances only in cave-mouth zones, a surface guard), in the voxel graph and `TerrainShape` together; owner: **break old saves** (bump `GENERATOR_VERSION`). Visuals (owner picked all four): floor, wall and ceiling coloured apart with depth bands; dark caves with a glow carried by the dragon (`DragonDef.glow_color`); a short dark cave fog; stalactites, stalagmites and glowing crystals placed from the seed (`CaveDecorDef` content). Shared `CaveSense` (from the ambience's cave detection). Scenario `caves`. Ask the owner for a full check (world generation changed). Tasks:
  - [x] Design note (task 1)
  - [x] Cave shapes, generator version 2, `CaveFinder`, console `cave` (task 2)
  - [x] Cave colours and darkness in the terrain shader (task 3)
  - [x] `CaveSense`, the dragon's glow, cave fog and ambient (task 4)
  - [x] Cave decor: stalactites, stalagmites, glowing crystals (task 5)
  - [x] Scenario `caves`, wiki, play-test checklist; full check on owner yes (task 6)
- [x] **Tail sweep** (`feature/tail-sweep`, owner request 2026-12-28; design note `docs/design/tail_sweep.md`): key Z; a whip of the tail round the back (`AttackPose.Kind.TAIL`) that hits and knocks back what is behind and beside; levels the ground round the dragon for a nest, owner: **cut and fill** (a new `DigOp` level kind, so the edit log becomes ordered; save format migration); a Flatness line in the nest report; a `tail` upgrade group (`heavy_tail`, `long_sweep`) in the U menu; HUD slot. Ask for a full check (protocol, edit log, save format). Tasks:
  - [x] Design note (task 1)
  - [x] The strike: input, pose, state flag, server hits and damage, impact, HUD slot (task 2)
  - [x] Knockback: `StatusEffects.push` for animals, NPC dragons, players' dragons (task 3)
  - [x] Levelling: `DigOp.Kind.LEVEL` cut and fill, ordered edits, edits format 2, protocol 40 (task 4)
  - [x] Nest flatness line (task 5)
  - [x] Upgrades `heavy_tail`, `long_sweep`, wiki, mp test (task 6); full check skipped by the owner (2026-12-28), merged into `staging` by pull request
- [x] **Wing gust** (`feature/wing-gust`, after the tail sweep is merged; owner request 2026-12-28; design note `docs/design/wing_gust.md`): key V; one big wing downstroke knocking smaller creatures, humans and riders back and down (a new knocked-down state) in a cone; push for human players too; upgrades `storm_wings` (group `gust`) and `tempest` (group `tempest`); HUD slot. Scenario `wing_gust`. Protocol 41. Tasks:
  - [x] Design note (task 1)
  - [x] The gust: input, `GustRules`, server cone and pushes, state flag, pose, `GustFx`, HUD slot (task 2)
  - [x] Knocked down for creatures; NPC riders thrown (task 3)
  - [x] Human players pushed and knocked down, mounted players thrown, tail sweep pushes humans; protocol 41 (task 4)
  - [x] Upgrades `storm_wings`, `tempest`, wiki, mp test (task 5); pull request into `staging` for the owner to open
- [x] **Gecko climbing** (`feature/gecko-climb`, made from `fix/climb-legs` (its PR goes into `staging` after that one is merged); owner request 2026-12-28; design note `docs/design/gecko_climb.md`, to write first): the climbing dragon lines up with every curve of the surface (body follows the local normal under each foot, not one ray), hangs from cave roofs and overhangs like a gecko, the camera follows the dragon's orientation **fully, upside down on a ceiling** in 3rd and 1st person, the head turns far toward where the player looks **everywhere** (ground, air, climbing), and a still clinging dragon rests: relaxed pose and stamina regained; **Z while resting on a wall or roof = sleep** (energy back; food and water drain less while asleep), and in singleplayer time runs ×8 until Z again. Tasks:
  - [x] Design note (task 1): read `climbing.md`, the camera (`dragon_camera.gd`, `first_person_rules.gd`), `TimeControl`, vitals drain; settle the open points below
  - [x] Body follows the surface's curve; hanging under roofs (task 2)
  - [x] Camera follows the dragon's orientation, 3rd and 1st person (task 3)
  - [x] Wider head range toward the aim (task 4)
  - [x] Resting and sleeping while clinging, time ×8, lower food/water drain asleep (task 5)
  - [x] Wiki, scenario on the test level (`roof` block), quick check (task 6)
- [x] **Head out of walls, night vision** (`feature/night-vision-fp-clip`, owner request 2026-12-29; design note `docs/design/night_vision.md`): in first person the camera no longer looks through cave walls (eye swept from the body, stops at the rock) and the dragon's neck pulls in while its snout would be in the terrain; night vision on G (lifts the dark at night and in caves, for your own view only), upgraded by **Night eyes** (brighter, further). `HeadClearance`, `NightVisionRules`, `NightVision`, console `nightvision`, scenario `cave_view`. **Play-test:** checklist in `docs/PLAYTEST.md`.
- [x] **Target highlight** (`feature/target-highlight`, owner play-test 2026-12-29; `docs/design/kin.md`, "Forgiving targeting"): what R would pick and the target held glow like the hunt sense (soft and bright), the R hint sits over the action bar; ring and name scroll removed. Unit `test_target_marker`, scenario `target`. **Play-test:** checklist in `docs/PLAYTEST.md`.
- [x] **More trees** (`feature/more-trees`, owner request 2026-12-30; design note `docs/design/trees.md`): redwood forests as a biome cut out of the forest (old saves still load), trees with hanging vines, 16 new kinds of tree over all biomes. Scenario `tree_types`. **Play-test:** checklist in `docs/PLAYTEST.md`.
- [x] **Scent compass** (`feature/smell-compass`, owner request 2027-01-01; design note `docs/design/scent_compass.md`): an arched line at the top of the screen with north and a coloured arch for each dragon smelled, tall when near and flat when far. Unit `test_scent_compass`, scenario `scent_compass`.
- [x] **Scent range 1000 m** (`feature/smell-range`, owner request 2027-01-01, in place of an upgrade): a constant; lairs of wild dragons past 600 m are smelled too.
