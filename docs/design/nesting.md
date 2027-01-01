# Nests, courtship, offspring (Phase 10)

Goal: a grown dragon makes a home and a family. It finds or digs a place that suits its species, builds a nest there, furnishes it, wins a mate, lays an egg, raises the young, and when it dies the player goes on as its offspring. Without offspring a death is still a new egg in the species' nest (Phase 8).

Play-test of the phase: **build a valid nest, court, raise a hatchling, die and continue as it.**

Two kinds of nest exist from now on:

- the **species' nest** (Phase 8, `NestSites`): one per species, from the seed, where new players start. Unchanged.
- **built nests** (this phase): made by players, server state, saved, sent to clients.

Everything that says what a species wants is data (rule 3): `NestDef` files in `content/nests/`. The rules are plain classes (rule 4).

## Nest suitability and founding a nest (task 1)

**What a species wants** is a `NestDef` (`content/nests/<species id>.tres`, registry kind `nests`; the id is the species' id, a species without a file cannot build). Each field is a wanted range; a field left at its default asks for nothing.

| Field | Meaning |
|---|---|
| `biomes` | Biomes the nest may be in (empty = the species' `home_biomes`) |
| `temperature_min`, `temperature_max` | Effective temperature of the place (the climate value, about −1..1, colder higher up) |
| `enclosure_min`, `enclosure_max` | Share (0..1) of the directions from the nest, level and upward, that end in rock or soil within 14 m: 0 = open land, 1 = a closed cave |
| `depth_min`, `depth_max` | Metres of the nest floor below the land surface above it (0 = on the surface; a burrow is deep) |
| `water_max` | Drinkable water (0.5 m deep) must be within this distance (m) |
| `materials` | Item id → how many the nest wants (task 2) |

**The survey.** `NestSurvey` (plain) measures a spot: biome, temperature, enclosure, depth, distance to water. It needs only the `TerrainShape`, the `BiomeSet` and a terrain function (`World.terrain_sdf`: formula plus the dug holes), so the server and every client get the same answer, and a dedicated server needs no voxels.

- *Enclosure*: 26 rays from 1.5 m above the nest floor (8 level, 8 at 35° up, 8 at 65° up, 2 near straight up), each marched in 1 m steps to 14 m; the share that hit solid ground.
- *Depth*: land surface height from the formula at (x, z) minus the nest floor height, not below 0.
- *Water*: `NestSites.water_near` rings widened to the def's `water_max` (at most 300 m).

**The score.** `NestRules.report(def, species, survey)` gives one line per requirement with a score 0..1: 1 inside the wanted range, falling in a straight line to 0 over a margin outside it (temperature 0.3, enclosure 0.3, depth 3 m, water half the allowed distance again; the biome is 1 or 0). The nest's **quality** is the lowest score (the weakest point decides). A nest may be founded where the quality is at least `NestRules.MIN_QUALITY` (0.5). Quality is kept on the nest; later tasks use it (courtship, incubation).

First guesses for the four species:

| Species | Biomes | Temperature | Enclosure | Depth | Water within |
|---|---|---|---|---|---|
| fire | volcanic, desert | ≥ 0.15 | any | any | 400 m (hot land is dry) |
| water | coast, swamp | any | any | ≤ 2 m | 30 m |
| ice | snow | ≤ −0.2 | ≥ 0.45 (an ice cave, a cleft, a dug hollow) | any | 300 m |
| earth | forest, plains | any | ≥ 0.6 | ≥ 3 m (a burrow it digs) | 200 m |

So a water dragon nests on an open shore, a fire dragon on hot open ground, an ice dragon needs shelter, and an earth dragon must dig.

**Founding.** A new action `nest` (default key **N**):

- *tap*: the HUD shows the survey of the spot where the dragon stands for 8 s: each requirement, what was measured, good or what is wrong ("Too open: 20 % enclosed, wants 60 %"), and the quality. Worked out on the player's machine.
- *hold 1.5 s*: asks the server to build (`request_nest`). The server surveys the spot itself and builds or refuses with a reason, shown on the HUD.

Who may build: a living dragon in a stage with `GrowthStageDef.can_nest` (adult only), standing on the ground (not flying, swimming or carrying), at least 25 m from every other nest (built or a species' nest). A player has **one** nest: building a new one gives up the old one (from task 5: refused while the old one holds eggs or young).

**The nest** is a `BuiltNest` record (plain): id, owner (player name), species, position (the nest floor), yaw, quality, the day it was founded, materials (task 2). `NestService` (`Session.nesting`, a node so its RPCs have a path) holds them on every machine: the server decides, clients mirror. There are few nests, so the whole list goes to every client on joining and after each change (`nest_list`, reliable); no interest ranges. Protocol 10.

**Look.** The `NestModel` of Phase 8 at the built nest's place, on the real floor (found with `terrain_sdf`, so it lies on a burrow's floor); the same size as a species' nest (task 2 makes it show its furnishing).

**Save.** A new file `nests.json` (kind `nests`, format 1): the list of nests and the next id. A save without the file has no built nests (older saves load unchanged).

**Console.** `nest check` (the survey where you stand, for your species or `nest check <species>`), `nest build` (build here, server), `nest list`, `nest remove`, `nest spot` (server: finds and moves you to a place that suits your species, for testing; an earth dragon gets a hollow dug for it).

**Tests.** `test_nest_rules` (scores, margins, weakest point, the four species' files), `test_nest_survey` (open ground, a dug chamber, depth, water), `test_built_nest` (dict and record round trips), `test_world_save` (nests file, a save without one). Scenario `nest_build`.

**As built (task 1).**

- `src/life/nest_def.gd` (`NestDef`, registry kind `nests`, checked: the id is a dragon type, biomes exist, no empty range) and `content/nests/fire|water|ice|earth.tres`. `GrowthStageDef.can_nest` (adult).
- `src/life/nest_survey.gd` (`NestSurvey.measure`, `floor_height`, `enclosure_at`, `ray_directions`, `water_distance`): 26 rays in 1 m steps to 14 m; the floor is the ground met within 4 m below the point (or the first air within 2 m above a point inside the ground); water on rings 20 m apart, 16 points each, out to the def's reach (at most 400 m). 0.8 ms a survey on seed 1. A pit 7 m wide scores 0.31 at 3 m deep and 0.92 at 10 m.
- `src/life/nest_rules.gd` (`NestRules.report`, `quality`, `is_buildable`, `describe`, `builder_refusal`, `range_score`, `search_reach`; `MIN_QUALITY` 0.5, `SPACING` 25 m). Report lines are named Land, Warmth, Shelter, Depth, Water; a requirement a def does not make gives no line.
- `src/life/built_nest.gd` (`BuiltNest`: dict for the save, record for the network). `src/life/nest_service.gd` (`NestService`, node `Session/Nesting`): `try_build(peer)`, `add`, `remove`, `nest_of(owner)`, `spacing_refusal`, `survey`, `to_save` / `from_save`, RPCs `request_nest`, `nest_answer`, `nest_list`; the `nest` key of the local dragon (`DragonInput.nest`, filled by `PlayerController`; a scenario or bot writes it) and the HUD message (`current_message`, 8 s; `Hud._draw_message`, top left). It draws a `NestModel` per nest under `World/BuiltNests`.
- `WorldSave.nests` and `nests.json` (`SaveMigrations` kind `nests`, format 1). Protocol 10. Input action `nest` (N).
- Console (`src/life/nest_commands.gd`): `nest check [species]`, `nest build`, `nest list`, `nest remove`, `nest spot [metres away]` (the nearest flat spot in the right land that scores 1 for land, warmth and water; for a species that wants shelter or depth it digs a hollow 7 m wide and at least 9 m deep there and puts the dragon on its floor). `nest` alone still shows the species' nest, and now also the player's own.
- Tests: `test_nest_rules` (7), `test_nest_survey` (6), `test_built_nest` (5: also the save file and a save without one). Scenario `nest_build` (earth: report and refusal on open ground, a hollow, too young, built on the hollow's floor, drawn, in the save, a second nest replaces the first, spacing, `nest remove`; screenshots report, built). Multiplayer test: BotA is moved to land that suits it, taps (report), holds (the server builds), BotB far away knows the nest, its place and owner, and its removal.
- Found on the way: the terrain's memory stream left a dug area without full detail after a 340 m round trip (the dragon froze at home). The terrain now runs in full load mode; scenario `dig_return` (see `docs/DECISIONS.md`).
- Not done here: a nest is not hurt by digging under it (the model stays where it was); a nest does nothing yet (no start point, no shelter): materials, mate, eggs and bloodline come in tasks 2 to 6.

## Materials and comfort (task 2)

A nest wants things brought to it: `NestDef.materials` (item id → count). Dragon parts (Phase 9: horn, claw, scale), and plain things found in the land (dry grass from bushes, sticks from dead trees: new `FoodDef`-like items that are not eaten; this is when `FoodItem` is renamed or gets a plain "thing" kind). An item dropped inside the nest ring is taken into the nest (it leaves the world's item list, the nest's count goes up and the model shows it: horns stuck round the ring, scales in the bed). `NestRules.comfort` = share of the wanted materials present; quality used by later tasks is site quality × (0.5 + 0.5 × comfort). The nest is drawn larger and fuller as comfort rises. Console `nest give <item> [n]`.

**As built (task 2).**

- *Things.* `FoodItem` was not renamed (it is in every system that handles items; a rename would touch them all for no gain): it gets a third kind beside food and parts, a plain **thing** (`FoodItem.thing`, `is_thing()`, `is_food()`, `material()`). `ThingDef` (`src/life/thing_def.gd`, registry kind `things`, shapes `bundle` and `stick`) with `content/things/dry_grass.tres` (1 kg) and `stick.tres` (3 kg); drawn by `ThingMesh`. A thing is carried, dropped and saved like a part (entities.json kind `thing`, no migration: an added kind), never eaten, never rots. The item record has one more field (`thing`): protocol 11. `FoodItems.FOOD` now means "has a FoodDef" and `PARTS` means "not food" (parts and things).
- *Where they come from.* `FloraDef.gives`, `gives_count`, `gives_regrow_seconds` (600 s): dry bush 3 dry grass, bush 1, reed 1; dead tree 4 sticks; oak, pine, snow pine, swamp tree, palm 1 stick each. A **claw strike** that hits no animal or dragon knocks one off the plant in front of the dragon (`CombatService.knock_off`, the plant nearest a point 0.6 claw reaches ahead of the feet, within 0.7 reach); it falls between the plant and the dragon. A bite was not used: a bite at a tree with nothing to bite clings to it. What is left on plants is `ThingHarvest` (a `PlantHarvest` counting `gives_count`; server only, not saved, as eaten plants).
- *Wishes* (first guesses; every thing wanted grows in the species' nesting land, `test_nest_materials` checks it):

| Species | Wants |
|---|---|
| fire | dry grass 6, horn 2, stick 2 (dry bushes in the desert, dead trees in volcanic land) |
| water | dry grass 8 (reeds), scale 2, stick 2 |
| ice | stick 4 (snow pines), scale 4 |
| earth | dry grass 6, stick 4, claw 2 |

- *Bringing them.* When a carried part or thing is let go (`CombatService.drop`), `NestService.take_in` looks for a nest whose ring it lies in (`NestRules.inside_ring`: within 3.6 m of the middle, level, and 3 m up or down): if that nest's species still wants it (`BuiltNest.take`, `NestRules.still_wanted`) the item leaves the world and the count goes up, else it stays on the ground. Any dragon may bring things to any nest. The giver is told on the HUD ("The nest takes the dry grass: comfort 17 %", "This nest wants no more scale."). A part's species does not matter (an earth horn counts as a horn).
- *Comfort and quality.* `NestRules.comfort` = wanted pieces present / wanted pieces (extras do not count); `NestRules.nest_quality` = place quality × (`BARE_SHARE` 0.5 + 0.5 × comfort); `BuiltNest.comfort()`, `worth()`. A species that wants nothing is always comfortable.
- *Report.* Tapping N within 6 m of your own nest shows the nest instead of the spot: "Your nest: place 100 %, comfort 0 %, quality 50 %", a line per material ("Dry grass 0 / 6") and what to do.
- *Look.* `NestModel` takes the materials: each dry grass heaps the bed 6 cm and lays a bundle on it, each stick lies along the ring, horns stand round the ring leaning out, claws lie on it, scales in the bed (parts in the nest species' colours, 1.8 × life size; at most 12 of a kind drawn). `NestService` redraws a nest when its materials change.
- Console: `nest give <material> [n]` (server, your nest), `nest status`, `thing <id>`. Tests: `test_nest_materials` (10). Scenario `nest_materials` (fire: build, the status report, three dry grass knocked off a dry bush then bare, one carried home and taken in, a horn taken, a scale refused, filled with `nest give`, drawn, saved; screenshots `bare`, `full`).
- Not done here: comfort is not used yet (courtship, incubation: tasks 3 and 5); materials never wear out or get stolen; a nest given up loses them; nothing tells a player which plants give things except trying.

## Courtship with a wild dragon (task 3)

> Phase 31 task c2: the display is now the **mating call** from the radial menu (the call wheel: T with the dragon targeted; until 2027-01-01 hold R on it) and courts only the dragon called; players pair by calling each other. See `docs/design/kin.md`, "Task c2 — plan".

No sexes: any two grown dragons can pair, of the same species or not (Phase 31, `docs/design/kin.md`; their young may be hybrids).

- New action `display` (default key **R**): the dragon rears, spreads its wings and calls (an animation flag in `DragonState`). Costs stamina.
- A wild adult of the player's species that would **warn** an adult player (`AggressionRules`) instead **watches** a player who displays before the warning runs out: `WildBrain` state `COURTED`. It stays 15 m off, faces the player, answers displays.
- `CourtshipRules` (plain): its interest 0..1 rises with each display (less each time), with gifts dropped in front of it (a gift's worth: `PartDef.gift_value`, its favourite foods from `DragonDef.energy_foods`, bigger for another species' horn than its own kind's scale), and is scaled by the suitor's nest quality (no nest: interest cannot pass 0.5). It falls slowly with time and to zero if struck.
- At interest 1 it accepts: it becomes the player's **mate** and follows the player home.

**As built (task 3).**

- *The display.* Action `display` (**R**, `DragonInput.display`). A press on the ground, not exhausted, starts a display: `Dragon.display_anim` runs 1.6 s (`DISPLAY_ANIM`; the dragon stands still meanwhile, then 0.5 s rest before the next). `DragonAnimator.displaying`: reared up 0.6 rad, wings spread and raised high with a shiver, fore legs lifted, head thrown up, jaw opening and closing in a call. Sent to others as `DragonState.FLAG2_DISPLAY` (second flags byte; no size change); protocol 12. NPCs get it from their service.
- *Cost.* The server sees a display begin (the display flag going on: its own dragon, or a client's reports) in `CourtshipService.server_tick` and charges `DragonDef.display_stamina` (12).
- *Rules.* `CourtshipRules` (`src/ai/courtship_rules.gd`): `can_court` (one species, both stages `can_nest`); `display_gain(seen)` = 0.15 × 0.8^seen (displays alone add up to at most 0.75 in one meeting; without a nest that is 0.375, under the 0.5 cap); `nest_factor` = 0.5 without a nest, else 0.5 + `BuiltNest.worth()` (a bare nest on a perfect place ×1, a full one ×1.5); `cap` 0.5 without a nest, else 1; `gift_worth`: a part's `PartDef.gift_value` (horn 0.3, claw 0.2, scale 0.12; half for a part of the wild dragon's own species), its favourite food (`DragonDef.energy_foods`) 0.3, other food 0.1 (times the share left), its own species' body and things (grass, sticks) nothing; `decay` 0.05 per in-game hour; accepts at 1. With a full nest about 9 displays win it alone; with a bare one gifts are needed.
- *The wild dragon.* `WildBrain` states `COURTED` ("watching a suitor") and `FOLLOW` ("following its mate"); fields `suitor`, `interest`, `displays_seen`, `gifts`, `courtships`, `mate`. `court(who, gain, limit)` is taken only while it warns that dragon or already watches it: it stands 15 m off facing it (no teeth, no warning clock) and answers each display 0.7 s later (`display`). It goes home with the suitor out of sight for 10 s, remembering it while interest lasts (a returning suitor is watched again at once, without a new warning); the displays' fade counts per meeting (`displays_seen` starts at 0 again when it goes home), so displays made before a nest was built do not spoil later ones. Struck by the suitor, interest and suitor are forgotten and it fights. `gift(who, gain, limit)`. At interest 1: `mate` = suitor, state `FOLLOW`: it keeps 7 m behind the mate, flying when the mate flies; only a dragon that strikes it draws it off. `mate_lost()` when the mate dies or leaves the game: home again. `set_interest` (console, tests).
- *Server.* `CourtshipService` (`Session.courtship`): `displayed(player)` tells every wild adult of the player's species within 40 m (`COURT_RANGE`); `offer(item, player)`: a part or food the suitor lets go (`CombatService.drop`, when no nest took it) within 5 m (`GIFT_RANGE`) of the courted dragon's mouth is taken (leaves the world). The suitor is told on the HUD through `NestService.tell` ("It watches you display: interest 8 %.", "It will go no further: you have no nest.", "The wild fire dragon accepts you! It follows you home."). `WildDragonService`: fills the mate's place in the senses, never takes out a dragon that follows its mate (wherever its lair is), leaves the mate out of the dragons it minds, and of those it would warn minds its suitor first.
- Console `court` (your nest's factor and the wild dragons of your species near you), `court display`, `court interest <0..1>`, `court accept`. `wild` shows courtship too.
- Tests: `test_courtship_rules` (6), `test_wild_brain` (+6), `test_dragon_state`, `test_dragon_animator` (display). Scenario `courtship_wild` (screenshots `display`, `follow`).
- Not done here: the follower does nothing at the nest yet (task 4: the mate); nothing is saved (a follower is lost on quitting); far from its lair it does not fight back against one that strikes it (the chase ends by its lair's distance); a display in the air does nothing; no sound for the call.

**Heard from far off (2026-12-30, `fix/mating-call-range`, owner request).** Owner: "It is impossible to get close enough to actually use the mating call." The call reached 40 m and was heard only by a dragon in `WARN` at the caller, so there were 10 s between being noticed (120 m) and being attacked to land, target (80 m) and call. Now (this replaces the reach and the `WARN` condition above):

- `EmoteRules.CALL_RANGE` 40 → 200 m, and R picks dragons from `TargetRules.DRAGON_RANGE` (200 m; animals and humans still 80 m), so a wild dragon can be called before it notices the caller (`AggressionRules.SIGHT` 120 m). Orders reach 200 m too (was 150).
- `WildBrain.hears`: it takes a call whatever it is doing, except with a mate, fleeing, watching, warning or fighting another dragon, or fighting the caller because it was struck. An attack that only ended a warning is calmed.
- `COURTED`, it comes to its suitor: it flies when far, runs when near, then stands 15 m off. It keeps the suitor in sight to `SUITOR_SIGHT` 230 m, also outside its territory, up to 1.5 radii from its lair.
- Pairing between players still needs them within 10 m of each other at a nest.
- Tests: scenario `courtship_far`; `test_wild_brain`, `test_target_rules`.

## The mate (task 4)

The mate is an NPC adult living at the player's nest (its wild territory stays empty). `MotherBrain` and `MotherService` are generalised to **guardians of a nest**: the species' nest has the mother, a built nest has the mate. The mate guards the nest (animals, strange dragons: `AggressionRules.guards_against`), fetches food for the young, never hurts the player or the young, and sits on the eggs while the player is away. It can be killed; then the player may court again. Saved with the nest (`nests.json` format 2).

**As built (task 4).**

- *Guardians.* `GuardianService` (`src/life/guardian_service.gd`) holds what every guardian of a nest does each tick (senses, `MotherBrain`, `NpcPilot`, threats, foes through `AggressionRules.guards_against`, food carried and put down); `MotherService` and the new `MateService` extend it. The record `Mother` is now `Guardian` (`nest_id`, `owner` for a mate). `MotherBrain` gained `resident` (with no young it guards on instead of leaving), `fetch_now()` (a trip with nobody to feed: console, tests) and `move_nest()`. Other guardians are no foes of a guardian.
- *Settling.* `MateService` (`Session.mates`): a wild dragon in `FOLLOW` on the ground within 20 m (`SETTLE_RANGE`) of its player's nest (same species, no mate yet) settles: `WildDragonService.release` takes it out of the wild (not a death), `BuiltNest.mate` gets `{species, health, seed, cell, since_day}`, and a guardian (`NpcDragon.KIND_MATE`, named "<player>'s mate") stands where it stood, walks to its post (5.5 m off the middle) and guards. HUD: "Your mate settles at your nest and guards it."
- *Guarding.* Always (young or not): animals within 25 m are driven off, any dragon it may hurt within 25 m of the nest is fought (chased to 40 m), one that hurt it anywhere in sight. It fetches food (`DragonDef.mother_food`) when the nest's young eat (none until task 5: `MateService.needs_of`).
- *Its player.* `NpcDragon.mate_of` = the player's name: `CombatService.can_hurt` is false both ways, so it never fights its player and the player cannot hurt it. Any other dragon can kill it.
- *In and out of the game.* It is in the game while a player is within 600 m of its nest (`Territories.SPAWN_RADIUS`) and taken out beyond 900 m, its health written to the record (also before every save: `MateService.store`). Brought back, it stands on the nest and walks to its post. Its wild territory (`cell`) stays empty while the record exists (`MateService.claims`).
- *A new nest.* `NestService.add` carries the old nest's `mate` over; the guardian moves there (`move_nest`, its post on the same side). A nest removed (console) takes its mate away.
- *Killed.* Its body is left as any dragon's; the record is cleared ("Your mate was killed. You may court again."). While a player has a mate (settled, or a wild dragon following it) wild dragons take no notice of its displays ("You have a mate already.").
- *Saved and sent.* `nests.json` format 2 (`mate` per nest; migration gives `{}`); the nest record to clients has it as a ninth field (protocol 13). Console `mate [settle|fetch]`.
- Tests: `test_mother_brain` (+3: resident, fetch, new nest), `test_built_nest` (mate round trips, old record), `test_save_migrations` (nests 1 → 2); scenario `mate` (screenshot `guard`).
- Not done here: it does not sit on eggs (task 5); its player's death does nothing to it (task 6); it has no hunger; with nobody near it is out of the game and nothing happens to it there.

## Eggs, incubation and young (task 5)

- With a mate, at the nest, holding the `nest` key lays an egg (one clutch of 1–2 at a time; a wait of some days between clutches).
- An egg is an NPC dragon in the `egg` stage belonging to the nest. It needs **warmth**: a parent within 4 m keeps it warm; alone it cools (faster in a poor nest, slower in a good one: quality), and a cold egg dies. Fire eggs like heat (a breath warms them), ice eggs keep longest. It hatches at the usual age.
- Young are NPC dragons with a `YoungBrain`: stay in the nest as hatchlings, eat what lies in the nest, follow a parent as juveniles, leave as adolescents (or stay until the player dies, see task 6). Hunger as the wild dragons' clock; starving young die.
- **Type-specific diets**: `DragonDef.young_foods` (food ids a hatchling accepts; e.g. fire: lizard meat and cooked meat, water: fish, ice: goat meat or frozen meat, earth: boar meat). The mate brings the right food; the player must hunt the right prey.
- Eggs and young are saved with the nest.

**As built (task 5).**

- *Laying.* Holding the nest key within 6 m of your own nest (`NestService.try_build` hands it to `BroodService.try_lay`) lays an egg: `BroodRules.lay_refusal` (alive, a stage that `can_nest`, a mate, on the ground, at least 25 % food; mouth empty), clutches of up to 2 (`CLUTCH_MAX`) laid within a day (`CLUTCH_WINDOW_DAYS`) of the first, the next clutch 3 days (`CLUTCH_WAIT_DAYS`) after the last began; an egg costs 25 % of the food bar (`LAY_FOOD`). The tap report at the nest lists the eggs and young, the young raised there and when the next clutch is due ("Hold the nest key to lay an egg."). A new nest is refused while the old one holds eggs or young.
- *Records.* `BuiltNest.young`: `{id, species, age, health, hunger, warmth, seed, laid_day}`, oldest first, plus `next_young`, `clutch_day`, `clutch_laid`, `raised`. Saved in `nests.json` format 3 (migration: none) and sent in the nest record (protocol 14). `BuiltNest.egg_count()`, `describe_young()` ("1 egg, 1 hatchling").
- *In the game.* `BroodService` (`Session.brood`, server): each record is an NPC dragon (`NpcDragon.KIND_YOUNG`, "<player>'s egg" / "<player>'s young") of the stage its age gives while a player is within 600 m of the nest, taken out at 900 m (its state written back; also before each save: `store()`). Eggs lie in the bed 0.7 m from the middle (`BroodRules.egg_spot`). Its age goes on at the growth speed; a new stage goes to every peer (`Session.set_npc_stage`, the `dragon_stage` RPC). `NpcDragon.mate_of` = the player: it, its player and the mate cannot hurt one another (`CombatService._is_family` now also between two NPCs of one player's nest).
- *Warmth.* Warmth 0..1 (1 when laid). A parent (its player or the mate, alive) within 4 m (`WARM_RANGE`) warms it to full in 0.5 in-game hours (`WARM_HOURS`); alone it loses 1 / (`DragonDef.egg_keep_hours` × the nest's worth clamped to 0.25..1.5) an hour: fire 1, water 1.2, earth 1.5, ice 3 hours at worth 1. A fire breath of its own species on a fire egg (`DragonDef.egg_breath_warms`; `AbilityService` checks the eggs in its cone, also its own family's) warms it instead of hurting it. Below 35 % its player is told "Your egg is getting cold!"; at 0 it dies ("Your egg went cold and died.", the broken shell is left).
- *The mate broods.* `MotherBrain.brood` (set by `MateService` from `BroodService.needs_brooding`: there are eggs and the player is not within 4 m of the nest): it guards from 1 m off the middle (`guard_spot()`, `BROOD_DISTANCE`) instead of its post, so it sits on the eggs. Out fetching food it leaves them alone.
- *Young.* `YoungBrain` (plain; `YoungSenses`): `EGG`, `NEST` (wanders within 1.8 m of the middle), `EAT` (hungry at 0.4: walks to the nearest food it eats, head down, until below 0.02), `FOLLOW` (a stage with `GrowthStageDef.follows_parent`, the juvenile: keeps 5 m from its player within 60 m, flies when it flies), `HOME`, `LEAVE` (`leaves_nest`, the adolescent: flies 300 m off; then `GONE`). Hunger rises 1 / 12 in-game hours × the stage's `hunger` (a hatchling empties in 8 hours); at 1 it loses its health over 6 hours ("Your hatchling starved."). It eats only `DragonDef.young_foods` (fire lizard meat, water fish meat, ice goat meat, earth boar meat) lying within 8 m of the nest's middle or 6 m of itself, at its eating speed (as a wild dragon eats). A hatchling starts 30 % hungry. Grown to an adolescent it leaves: the record goes, `raised` goes up ("Your young fire dragon is grown and leaves the nest (1 raised).") and it flies off and is taken out after 40 s.
- *The mate feeds them.* `MateService.needs_of` = `BroodService.needs_of` (eggs count as young, hatched ones as eaters, portions by stage): the mate fetches `mother_food` every 3 in-game hours while there are eaters and none of its food is left at the nest.
- Console `young [lay | age <days> [id] | hungry | cold]`. Tests: `test_brood_rules` (9), `test_young_brain` (8), `test_mother_brain` (+1 brooding), `test_built_nest` (young in the round trips, counting), `test_save_migrations` (nests 2 → 3). Scenario `brood` (47 checks; screenshots `eggs`, `hatchling`).
- Not done here: nothing happens to eggs and young out of the game (nobody within 900 m): eggs neither cool nor hatch. Young have no thirst. The young stand on the ground under a heaped bed (a hatchling in a full nest is half hidden in it). Only the player and the mate warm eggs (another player of the pair: task 7). The player's death does nothing to them yet (task 6).

## Bloodline (task 6)

When a player's dragon dies: if a living young dragon of its nest exists, the player **continues as the oldest**: the NPC is removed and the player's dragon takes its place, age, health and hunger; the nest and the remaining family stay theirs (the mate becomes its parent and still feeds it while young). Otherwise: a new egg in the species' nest, as before, and the built nest is given up. The HUD says which. A lineage count (generation) is kept per player and saved.

**As built (task 6).**

- *Rules.* `BloodlineRules` (`src/life/bloodline_rules.gd`, plain): `heir_index` (the oldest of the nest's records, of any species since Phase 31, by age, the first laid among equals; an egg may be the heir), `next_generation` (one more when the player lives on, `FIRST` = 1 for a new line), `food_share` (1 − the young's hunger; an egg is never hungry), and the HUD lines `continue_lines` / `new_line_lines`.
- *When.* At the end of the death countdown (`Session.respawn_player`, only for a dead dragon; the `respawn` command on a living one is unchanged). `BroodService.heir_of(owner, species)` / `take_heir`: the record leaves the nest and its NPC is removed (no death, no body); the player's dragon takes its age (`set_player_age`), place and facing (the NPC's, or its egg spot when out of the game), health and hunger (food bar = 1 − hunger; water and stamina full). The player's own body is left where it died, as before. "You live on as your young hatchling: generation 2." and "Your mate still guards the nest and feeds you." (an egg: "Your mate still guards the nest.").
- *No heir.* A new life at the start stage as before; the built nest is removed (`Session._give_up_nest`: the mate leaves with it, its wild territory is free again), the generation goes back to 1. "You left no young. You start again as a new egg in the fire dragons' nest. Your line ended after 3 generations. Your nest is given up." (lines left out when they do not apply). A player that had no nest is only told where it starts.
- *Left the game while dead.* `Session._add_player` does the same on joining with a dead saved dragon of the same species: it starts as its heir (generation + 1), else fresh with its nest given up.
- *A young player in its own nest.* The mate counts it as one of the young it feeds (`BroodService.needs_of`), and the species' mother does not come for a player that has a built nest of its species (`MotherService._has_own_nest`). A player too young to nest is not a parent to the rest of the brood (`BroodService._parent_dragon`): its brothers and sisters do not follow it and it does not warm the eggs, so the mate sits on them. The nest stays the player's (its report, its name); it cannot lay until it is grown.
- *Saved.* `NetPlayer.generation`, `players.json` format 4 (`generation`, migration: 1). Not sent to clients (only the HUD lines are).
- Console `bloodline [<generation>]` (your generation and who you would live on as). Tests: `test_bloodline_rules` (7), `test_save_migrations` (+1). Scenario `bloodline` (two processes: dies away from the nest and lives on as the hatchling; dies again and is saved dead; the second process loads it as the egg, generation 3; killed with no young left, its line ends and the nest is given up; the saved generation is read back).
- Not done here: the mate stays the nest's mate when the young player grows up (it is "its mate" then: the player can lay with its parent). Siblings are not the player's: grown siblings leave as before. Only the player's own nest counts (pairs of players: task 7).

## Courtship between players, multiplayer, balance (task 7)

> Phase 31 task c2: the display is now the **mating call** from the radial menu (the call wheel: T with the dragon targeted; until 2027-01-01 hold R on it) and courts only the dragon called; players pair by calling each other. See `docs/design/kin.md`, "Task c2 — plan".

Two adult players of one species pair by displaying to each other within 10 m near a nest one of them owns; the nest then belongs to both, both may lay, feed and warm, and either continues as offspring on death (the oldest free young). Multiplayer test for all of the phase; scenarios `courtship`, `family`, `bloodline`; balance test for incubation, feeding load and time to raise a hatchling; docs and play-test checklist.

**As built (task 7).**

- *Pairing.* `PairRules` (`src/ai/pair_rules.gd`, plain; one side is a `PairSide`): two living adults, any species since Phase 31 (`CourtshipRules.can_court`) within 10 m (`PAIR_RANGE`), neither with a mate (settled, following, or a partner already), and one of them within 25 m (`NEST_RANGE`) of a nest it owns: the nearer such nest is theirs (`home_of`). The other's own nest, if any, is given up; refused while it holds eggs or young. Refusals: "Come within 10 m of each other", "Bob has a mate already", "Ann shares a nest already", "Pair at a nest one of you built (within 25 m of it)", "Ann's nest holds 1 egg: it cannot be given up".
- *How.* `CourtshipService` keeps the server time of each player's last display. A display seen by another player within 10 m who displayed in the 8 s before (`ANSWER_SECONDS`) answers it: `try_pair` (both told the outcome; "You and Bob are a pair! The nest is yours together."). Otherwise, when they could pair, the other is asked ("Ann displays to you. Display back (R) to pair with it.") and the wild dragons take no notice of that display; when they could not, nothing is said and the display goes to the wild dragons as before.
- *The shared nest.* `BuiltNest.partner` (the second player's name; `owner` stays the first). `belongs_to`, `owners()`, `other_of`. `NestService.nest_of(name)` finds a shared nest for either, so the report, laying, the mother staying away, bloodline and the console work for both. Both may lay (a partner counts as the mate for `BroodRules.lay_refusal`), both warm eggs (`BroodService._parent_near`), juveniles follow the nearer of them, both are told about the nest's eggs and young (`NestService.tell_family`). A paired nest has no NPC mate (a pair counts as having a mate: wild dragons take no notice of their displays and no follower settles there). A player in a pair cannot build another nest ("You share a nest with Bob: you cannot build another"); console `nest leave` leaves the pair.
- *Family.* The two of a pair, and each of them and the nest's eggs and young, cannot hurt each other (`NestService.same_family`; `CombatRules.can_hurt` now honours `family` between players too).
- *Bloodline in a pair.* Either lives on as the oldest of the nest's young (`heir_of` through `nest_of`); "Bob still keeps the nest: it must feed you." A player of a pair that dies with no young leaves the pair: the nest stays with the other, who owns it from now on (`NestService.leave`, which hands the NPCs of the nest to the new owner: `MateService.rename_owner`, `BroodService.rename_owner`); "Your nest stays with Bob." The pair stays a pair when one of them lives on as their young (the players decide; either may `nest leave`).
- *The mate when a young player grows up* (open question of task 6, decided). When a player lives on as its young in a nest with a mate, the mate becomes its parent (`BuiltNest.mate["parent_of"]` = the player, saved with the mate). When that player is grown (a stage with `can_nest`), the parent leaves the nest (taken out, not killed; its wild territory fills again): "You are grown: your parent leaves the nest. It is yours now; court a mate of your own." The nest, its materials and any younger siblings stay the player's.
- *Saved and sent.* `nests.json` format 4 (`partner`, migration ""); the nest record carries it as field 14 (protocol 15).
- *Balance* (`test_family_balance`, prints its table). Incubation: an egg hatches 2.4 in-game hours (2 real minutes) after laying; alone it keeps warm `egg_keep_hours` × the nest's worth, now clamped to **0.5**..1.5 (was 0.25): fire 0.5 h in a poor nest, 1.5 h in a full one (75 real seconds), ice 1.5 / 4.5 h. A parent now warms an egg to full in **0.25** in-game hours (was 0.5), faster than it cools in the worst nest: before, a fire egg in a poor nest went cold in 12 real seconds and took longer to warm than to cool. Feeding: a hatchling eats 3 stomachs a day (2.2 pieces of meat), a juvenile 2.5 (3.1 pieces); one piece keeps either fed 8 in-game hours (6–7 real minutes); a mate's trip brings more than the young use until the next (0.67 against 0.38 stomachs for a hatchling). Raising: a hatchling leaves as an adolescent 4.9 days after hatching (98 real minutes at time scale 1); a new clutch may come every 3 days, after the last clutch can walk with its parents. Scenario `family` plays it at time scale 6 (the egg, by its parent: never below 90 % warm) and 3 (the hatchling, its parent away for 8 in-game hours: fed by the mate, hungriest 0.65; at time scale 6 the mate's flights, which take real seconds, left it at 0.99).
- Console `nest pair <player>` (pairs at once, distances aside), `nest leave`; `bloodline` says where a shared nest goes. Tests: `test_pair_rules` (6), `test_family_balance` (3), `test_built_nest` (+1 pair), `test_bloodline_rules` (+1), `test_combat_rules` (+1), `test_save_migrations` (nests 3 → 4). Scenario `family` (22 checks). Courtship between players needs two machines, so it is in the multiplayer test (`_family`: BotA displays, BotB is asked and answers, both clients know the pair; BotB lays with the nest key; each of them alone warms the egg; they cannot hurt each other or the egg; BotB dies and lives on as the egg on its own client, generation 2; dies again with no young and the nest stays with BotA), not a single-process `courtship` scenario.
- Not done here: no NPC mate for a pair, and a pair cannot take in a wild mate; two pairs cannot share a nest; nothing tells a player which other players are free to pair.

## Tasks

1. Nest suitability and founding a nest: `NestDef` content, `NestSurvey`, `NestRules`, `BuiltNest`, `NestService`, the `nest` key and HUD report, the nest drawn, `nests.json`, console, scenario `nest_build`.
2. Materials and comfort: nest materials (dragon parts, grass, sticks), bringing them, comfort and the nest's look.
3. Courtship with a wild dragon: `display` action, `CourtshipRules`, `WildBrain` state `COURTED`, gifts, acceptance.
4. The mate: guardian of a built nest (generalised mother), guards and feeds, saved.
5. Eggs, incubation and young: laying, warmth, `YoungBrain`, diets, growth, saved.
6. Bloodline: continue as offspring on death, else a new egg; generations.
7. Courtship between players, multiplayer test, scenarios, balance, docs.
