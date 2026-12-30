# Dragon types and abilities (Phase 7)

Goal: four species — Fire, Water, Ice, Earth — that play differently. Each is one `DragonDef` file (stats, colours, model variation, home biomes) naming one ability. The ability uses the energy bar that Phase 5 already has (now "the ability bar"); it is refilled mainly by eating the species' own foods, and later by eating parts of dead dragons of the same species.

Everything new is data (rule 3): a fifth species is one `content/dragons/<id>.tres` plus, if it needs a new kind of effect, one `content/abilities/<id>.tres`. New *kinds* of effect (beyond the ones below) need code.

## Species (task 1)

All four share the skeleton, the animation and the movement code. They differ only in `DragonDef` numbers. Fire stays the reference (all its numbers are the Phase 2–6 defaults).

| | Fire | Water | Ice | Earth |
|---|---|---|---|---|
| Role | All-rounder, fast flier | Swimmer | Glider, endurance | Heavy fighter, digger |
| Home biomes | volcanic, desert | coast, swamp | snow | forest, plains |
| Look | Red, swept-back horns, spade tail | Blue-green, long slender tail with a fin, head fins, low ridge | Pale blue-white, long neck, tall upright horns, tall ridge, spiked tail | Brown-grey, bulky, short wings, short thick horns, club tail, big ridge |
| Proportions | reference | body thinner (0.55), tail 5.2, legs shorter | neck 2.7, wings 6.9 | body 0.75, legs 1.35, wings 5.8, tail 3.8 |
| Land | 5 / 11 m/s | 4.5 / 10 | 5 / 11 | 4.5 / 10 |
| Air | flap 16, sprint 24, glide sink 2.2 | flap 15, sprint 22 | flap 15, sprint 22, glide 19 m/s sinking 1.7 | flap 14, sprint 20, climb 6, glide sink 2.6 |
| Water | swim 4 / 6.5, up/down 3 | swim 7.5 / 11, up/down 5, turn 3 | reference | swim 3.5 / 5.5 |
| Vitals | reference | water lasts 33 min (not 20), drinks faster | health 110, stamina 120, food lasts 36 min | health 130, stamina 110, flapping costs 9/s |
| Fighting | reference | reference | reference | bite 30, claw 24, carry 180 kg |
| Digging | 2 bites/s, 1.8 m | reference | reference | 3 bites/s, 2.1 m, 1.5 stamina a bite |

These are first guesses for play-test.

**Model variation** (new `DragonDef` "Look" fields, read by `DragonMeshBuilder` only):

| Field | Meaning |
|---|---|
| `horn_length` | Length of the two head horns (m) |
| `horn_rise` | 0 = swept straight back, 1 = pointing up |
| `ridge_height` | Tallest back spike (m); 0 = no ridge |
| `tail_tip` | `spade`, `fin`, `club`, `spikes` or `none` |
| `head_fins` | Fins on the sides of the head (water) |

**Home biomes** (`home_biomes`, biome ids, checked by `ContentRegistry`): where the species feels at home. Used later for where an egg starts (Phase 8), wild dragon spawning (Phase 9) and nest suitability (Phase 10). In Phase 7 only shown (`dragontypes`) and validated.

**Choosing a species** until the start menu exists (Phase 12): `tools/run.sh -- --dragon=water` (already there since Phase 3; peers send it in `hello`). Console `dragontypes` lists every species with its main numbers. The saved player does not remember its species yet (the command line decides).

## Ability bar and key (task 2)

- The bar is the existing `energy` stat (violet, HUD label renamed "Ability"). It no longer refills by itself at 2/s: it trickles back at 0.2/s (empty → full in about 8 minutes), so a player who cannot find the right food is never locked out for good, but eating is the real way to refill.
- **Key: `ability`, default `Q`** (hold). The roadmap said `F`, but `F` has been eat since Phase 5 and eating and breathing fire are both "hold in front of the mouth" actions, so one key for both would guess wrong. `Q` sits next to `E` (dig) under the left hand. Owner to confirm in play-test; rebindable anyway (rule 6).
- `DragonInput.ability` (held) goes to the server with the other buttons (a `DragonState` flag); the server decides everything. Every peer sees the effect from the flag (breath particles from the mouth, aimed where the head looks).
- Using an ability with an empty bar does nothing (a short "fizzle" puff on the owner's screen).

**As built (task 2).** `Dragon.breathing` is decided by the owner (key held, alive, bar ≥ `AbilityRules.BREATH_MIN` 0.5; holding on with too little stops the breath until the key is let go) and travels as `DragonState.FLAG_BREATH`; the server re-checks it against its own bar and spends `energy_per_second × ability_cost` (`AbilityService._breathe`). A projectile ability snaps the head on the press and asks the server (`request_shoot`); the server shoots from `AbilityRules.mouth` along `AbilityRules.aim` (look direction, limited to how far the neck turns) plus the dragon's velocity, flies it on `World.terrain_sdf` and sends clients one `projectile_fired`; they replay the same arc for the picture. `AbilityView` (client only) draws every breath, landing dust and fizzle puff from one shared MultiMesh of flat hexagons; rocks are small low-poly spheres. Console: `ability [id]`, `abilities`. World ratio `ability_cost` (creative = free).

## Abilities (task 2–3)

`AbilityDef` (`content/abilities/<id>.tres`), named by `DragonDef.ability`:

| Field | Meaning |
|---|---|
| `kind` | `breath` (held: a cone in front of the mouth while energy lasts) or `projectile` (one shot per press, flies on a ballistic arc) |
| `energy_per_second` / `energy_per_use` | Cost (breath / projectile) |
| `range`, `cone_angle` | Breath: reach (m) and half-angle; projectile: launch speed (m/s) and gravity |
| `damage_per_second` / `damage` | To animals and dragons (× `damage_dealt` setting; dragons through `Vitals.damage`) |
| `effect`, `effect_strength`, `effect_seconds` | `burn` (keeps hurting for a while, animal flees), `push` (knock-back away from the mouth), `slow` (speed × strength), `none` |
| `plant_effect` | `burn` (edible plants hit are eaten bare, as if harvested), `water` (bare plants hit regrow at once), `none` |
| `corpse_effect` | `cook` (corpse gives +50 % food), `freeze` (rot clock paused while frozen, i.e. `rot_at` pushed back), `none` |
| `dig_boost` | Multiplier on dig radius and rate while the ability key is held during digging (costs `energy_per_second`) |
| `color`, `particle_size` | How it looks |

| Species | Ability | Cost | Hit | Effect |
|---|---|---|---|---|
| Fire | Fire breath: cone 14 m, ±18° | 12/s (8 s from full) | 20/s | `burn` 5/s for 4 s; burns edible plants bare; cooks corpses |
| Water | Water jet: cone 18 m, ±8° | 10/s | 6/s | `push` 12 m/s away; bare plants regrow |
| Ice | Frost breath: cone 12 m, ±20° | 12/s | 12/s | `slow` to 30 % for 5 s; freezes corpses (no rot for 10 min) |
| Earth | Rock spit: projectile 35 m/s, gravity 12 | 15 per shot (6 shots), 0.8 s cooldown | 45 on hit (splash 1.5 m) | knocks a small crater (dig op r 1.2) where it lands; **dig boost** ×1.6 when Q is held while digging |

**Server.** `AbilityRules` (plain class, unit-tested): cone test, projectile step, energy cost, effect application maths. `AbilityService` (Session/Abilities, server): for every dragon with the flag set, 10 times a second, spends energy, finds animals (`FaunaService`), dragons and food items in the cone and applies damage and effects; runs projectiles and sends rock spit landings as normal dig ops (rule 2: an edit, not voxels). Animal effects (`burn`, `slow`, `push`) live in `Creature` as timers the brain and motion read.

**Clients.** `AbilityView` draws breath as a stream of flat-shaded quads (one `MultiMeshInstance3D` per dragon, ~40 instances, no GPU particles to keep headless/server clean) from the mouth along the head direction, coloured from the def. Projectiles are replicated like items (short-lived, position + velocity, drawn as a rock). Burning and frozen animals get a tint.

**As built (task 3).** `AbilityService._breath_hits` runs 10 times a second on the server for every breathing dragon: animals (`CombatRules.centre/radius`), other players' dragons (chest, half the body length), corpses and edible plants (`FloraFinder.within`) inside `AbilityRules.in_cone` take `damage_per_second × 0.1 × damage_dealt` and the effect. Effects live in `StatusEffects` (one per `Creature`; per dragon, burning on the server's `NetPlayer.effects` and slow/push on the owner's `Dragon.effects`, sent by the `ability_hit` RPC). A hit animal runs from the hit for at least 2 s (`Creature.scared`, fish dive); slowed animals and dragons move at `effect_strength` of their speed (dragons: running, swimming, flapping; gliding unchanged); a push slides them along the jet, fading out over `effect_seconds` (land animals stop at deep water). Burning and slowed animals are tinted (a byte in `CreatureState`). Corpses: `AbilityRules.cook` (portions × 1.5, once) and `freeze` (`frozen_until`, `rot_at` pushed back); both saved and drawn tinted (`FoodItem.shown`). Rock spit: each server tick a shot is tested against animals and dragons other than its shooter (`shot_hits`); where it stops, `damage` to everything within `splash_radius`, and on the ground a crater (a normal dig op); clients stop their replay on `projectile_hit`. Dig boost: Q held while digging (earth) makes bites `dig_boost` × faster and bigger, paid at `energy_per_second`; the press does not shoot then. Console: `ability` shows hits, boosted digs, effects on the player and world counts; `creatures` shows effects on animals.

**PvP.** Abilities hit other dragons (damage, push, slow) through `Vitals.damage` and movement effects on `DragonMotion` (slow = speed limit; push = velocity added on the server, sent back as a correction). Damage between players is gated by the world setting `damage_dealt` like claws; since Phase 9 the world ratio `pvp` is applied on top (0 = abilities do nothing to other players), and abilities reach NPC dragons too (`docs/design/npc_dragons.md`).

## Aiming (owner play-test 2026-12-27)

The owner: "the dragons do not always fire their abilities where the crosshair is aiming". Measured first (scenario `aim_crosshair`, which turns the real camera so the crosshair is on a ground spot, takes the spot the camera's centre ray meets, spits a rock and compares): rocks aimed 8–10 m away landed up to 130 m off, at the side 19 m off, from the air 22 m off; at 25–70 m they landed within 1.5–4 m only because the drop happened to cancel the error.

**Causes.**
1. *Pitch.* The crosshair's ray is the camera's: pitched `look_pitch + DragonCamera.REST_PITCH` (the camera at rest looks 0.3 rad, 17°, down at the dragon), while the breath and shots went at `look_pitch` (`AbilityRules.aim`), so always 17° higher than the crosshair.
2. *Parallax.* The crosshair's ray starts at the camera's orbit point 3 m over the dragon's origin (`CombatRules.aim_ray`); the breath leaves the mouth, metres ahead and lower. Two parallel lines from different starts never meet at the spot.
3. *Drop and own speed.* A heavy shot (rock spit 35 m/s, gravity 12) falls metres over its flight, and it carries the dragon's own velocity.
4. *Head reach.* Shots were held to 1.3 rad (75°) to the side and 0.9 rad (52°) up or down: aiming beside a standing dragon or steeply down from the air went to the limit, not to the crosshair.
5. *First person.* The first-person view starts at the eye and is level at rest pitch, but the server's ray was still the third-person one, so bites and targets in first person used a ray 17° lower from the wrong place.
6. *Stale aim.* A client's shot used the server's copy of its look, which trails the client by the network delay; a quick turn and press shot where it looked a moment before. (Half-precision angles, about 0.002 rad, are not a cause.)

**Fix.** `AimRules` (plain, `test_aim_rules`): a player's breath and shots go **from the mouth toward the spot the crosshair shows**. `AbilityService.crosshair_spot` follows the crosshair's ray (`Dragon.aim_ray`: the camera's orbit point, or in first person the eye `AimRules.eye`, level at rest) to the terrain (physics ray, up to `AimRules.FAR` 150 m), the sea's surface (`AimRules.water_hit`; not from under water) or the first body it passes through (the `Targeting` candidates as balls, `AimRules.ball_hit`; not its own body, not what it carries, not a body round the ray's start); meeting nothing, the spot is 150 m along the ray. A breath's axis is `AimRules.toward` that spot; a shot's is `AimRules.shot_direction`: the low ballistic arc onto the spot (out of reach, the throw that goes farthest toward it), aimed off by the dragon's own velocity times the time in flight (three rounds), straight along the ray when the crosshair is on the sky. The head now reaches `AimRules.YAW_MAX` 1.9 rad (as far as the drawn head turns) and `PITCH_MAX` 1.4 rad. `DragonInput.first_person` travels in a third `DragonState` flags byte (32 bytes now); the shot request carries the look of the press (`request_shoot(look_yaw, look_pitch, first_person)`). Clients draw every player's breath along the same `AbilityService.aim_of`. NPC dragons aim with their heads as before (`AbilityRules.aim`; their brains aim at the mouth). Scenario helper `AbilityScenario.aim_at` now puts the crosshair on the point.

**Measured after** (`aim_crosshair`): rocks land 0.0–0.2 m from the crosshair's spot at 8–80 m, zoomed in (6 m) and out (40 m), in first person and from 20 m up while climbing; 1.3 m at the edge of the head's reach (1.8 rad to the side); the breath's axis passes within 0.2 m of the spot.

**Trunks (fix 2026-12-29, `fix/staging-scenarios`).** Forest trees are not in the physics world, so the crosshair's ray went past a trunk to the ground behind it and a rock spat at a tree landed 3 m beyond it (scenario `world_effects` failed "The tree is knocked down"; most likely since this fix, not bisected). Now the ray stops at the first climbable trunk within `AimRules.TRUNK_REACH` 80 m (`FloraFinder.trunk_hit`, an upright cylinder `AimRules.trunk_hit` of 0.4 × scale from the foot to `trunk_height` × scale; knocked and burnt trees are left out), and on the server a dragon's shot that flies into such a trunk lands there (`AbilityService._meets_trunk`, as castle walls and farm buildings stop it). Archers', catapults' and human players' shots still pass through the forest.

**Limits.** A hill the camera sees over but the mouth does not still takes a straight breath or a low arc (the scenario picks spots in plain view of both). Moving targets are not led. The drawn head still looks along `look_pitch`, so it points a little over a near spot while the breath goes to it. The breath's server copy of a client's look still trails by the network delay (a held breath, not one press).

## Recharge (task 4–5)

- `FoodDef` gets nothing new; instead `DragonDef.energy_foods` maps a food id to energy per whole portion. Eating (hold F) that food fills food/water as before **and** the bar. Other species get only food from it.
- New foods so each species has something in its home biomes:

| Species | Animal | Plant |
|---|---|---|
| Fire | lizard (`lizard_meat`, desert/volcanic) | fire pepper bush (new flora, volcanic/desert) |
| Water | fish (`fish_meat`) | reeds (swamp/coast, now edible) |
| Ice | goat (`goat_meat`, snow/mountains) | frost berries (new bush, snow) |
| Earth | boar (`boar_meat`) | crystal outcrop (new rock flora, forest/plains; "eaten" like a bush) |

  Fauna get their own `meat_food` ids; plain `meat` stays for deer, rabbits, wolves and the `food` command.
- **As built (task 4).** `FeedRules.take_in` adds food, water and `energy_per_portion × portions`; `FeedRules.portions_per_tick` eats `eat_rate` points a second of whichever of food, water or energy the food gives most, so energy-rich food takes longer to eat; `FeedRules.wants` lets a dragon with full food and water still eat its own species' food while its bar has room (and leaves crystal alone if it is not an earth dragon). Same code for food items (corpses, lumps) and plants in `Session._feed`.
- Numbers (energy per whole portion; the bar holds 100): fire `lizard_meat` 120 (a lizard ≈ 30), `fire_pepper` 12 (a bush of 3 = 36); water `fish_meat` 100 (a fish ≈ 30), `reed_shoots` 15 (2 per reed = 30); ice `goat_meat` 45 (a goat ≈ 45), `frost_berries` 12 (36 a bush); earth `boar_meat` 25 (a boar ≈ 44), `crystal` 18 (36 an outcrop). Every animal meat is 40 food / 5 water per portion like plain `meat` (fish 10 water). Plants: `fire_pepper_bush` (berry-bush shape, red peppers; volcanic 4, desert 2.5 per ha), `frost_berry_bush` (pale blue; snow 6), `crystal_outcrop` (new mesh kind `crystal`; forest 2, plains 3), reeds 2 servings, regrow 400–600 s.
- **Same-type dragon parts (task 5).** A dead dragon leaves a corpse (a `FoodItem` with `dragon_type` set, drawn as the dragon on its side, meat by size, rots like animals). Eating a corpse of one's own species gives a lot of energy (`same_type_energy`, 60 per portion). Until Phase 9 (wild dragons) the only dead dragons are players; the console `dragoncorpse <type>` makes one for testing. Death still respawns the player (Phase 8 replaces that).
- **As built (task 5).** `Session.respawn_player` leaves the dead body as a corpse where it lay (`Session.make_dragon_corpse`): a `FoodItem` with `dragon_type` and `yaw`, food `dragon_meat` (40 food, 6 water), `DragonDef.corpse_meat` 360 (9 portions), `corpse_mass` 900 kg (too heavy to carry), `corpse_rot_seconds` 900. `DragonDef.energy_for_item` gives `same_type_energy` for its own species' corpse, 0 for others; `Session._feed` uses it, so eating speed (25 energy/s) and "wants" work as for other recharge food: a whole dead dragon of one's own species is 540 energy. Drawn by `FoodItems` as a `DragonModel` posed dead once; fire cooks it, frost freezes it, wolves eat it (all corpse code now asks `FoodItem.is_corpse()`). Its reach counts the body's width (`reach_extra`). Console `dragoncorpse <type> [size] [rot seconds]`.

## Wildfire (owner request 2026-11-27)

Owner: "When the fire dragon uses his fire ability I want the fire to spawn where the ability hits. This fire should damage anything touching it ... set fire to trees and if burning trees are close enough to any other tree it could set a tree that is not burning on fire ... It should last for a while. We cannot make it performance heavy ... It should be limited on how large a fire can get but we need to be able to set it with commands for testing."

**What burns.** A fire breath (an ability with `plant_effect = burn`) lights, on every hit pass (10 a second):
- **the ground** where the cone's middle meets it (else its lower edge, so a level breath still licks the ground), not under water: burning ground, 1.6 m round, 20 s; a breath within 2.5 m of burning ground feeds it (it burns longer) instead of lighting another. Fresh ground does no harm for its first second (it is catching).
- **plants in the cone**: each flammable plant has a chance of `0.35 × flammability` a pass, so a tree catches in about a second of breath.

Plants are data: `FloraDef.flammability` (0–1; rocks and crystal 0, pines 0.9, dry bushes and dead trees 1, swamp trees 0.25) and `burn_seconds` (trees 35–45 s, bushes 8–15 s). Burning ground lights plants within 2.5 m of its edge (0.35 a second × flammability).

**Spread.** A plant burning for 4 s passes the fire on to flammable plants within its reach (`2 + 2 × scale` m, foot to foot; an oak of scale 2.8 reaches 7.6 m), once a second, with chance `0.12 × flammability × (1 − distance / reach) × spread ratio`. Forest trees stand ~7 m apart, so a pine forest burns on, a swamp barely, and a gap of open ground stops it.

**Limits.** Each fire belongs to a **blaze**: a dragon's breath feeds its one live blaze (a new one once everything it lit is out); the console lights a new blaze each time. A blaze lights at most **150 plants** over its life (40 until the 2026-12-27 play-test) (`fire max <n>`), at most **300 fires** burn at once (`fire limit <n>`), at most 4000 burnt plants are remembered (the oldest grow back first). `fire spread <ratio>` and `fire burn <ratio>` scale the spread chance and how long new fires burn (0 spread = never spreads). None of these are saved or world settings: they are for testing; the defaults are the game.

**Burnt down.** A plant that burns out is burnt: gone (not drawn, not eaten from, not climbed, no sticks) for **3 in-game days** (game time, so the time menu and `time` skip it too; 30 real minutes before 2026-12-27), then it grows back. A plant knocked down by a rock spit stands again after 1.5 in-game days. A climbable tree leaves its own charred wood meanwhile (`FloraMeshes.build_charred`: a redwood a tall black spire with stubs, a mangrove its stilt roots, an acacia its bare fork), standing the way the tree stood. **Every kind of tree must catch fire (flammability at least 0.2) and have a charred version** (owner rule 2026-12-30; `test_flora_meshes`, scenario `tree_fire`). A breath meets a tree anywhere up its trunk (`FireRules.breath_target`), so a giant can be lit at its foot or from the air at its crown. Fires and burnt plants are not saved (like eaten plants, `PlantHarvest`): a reload regrows the forest.

**Harm.** Four times a second everything touching a fire (a ground patch to 1.8 m up; a burning plant's crown and trunk, so a dragon perched in it too) takes **12 damage a second** and is set burning for 3 s at 4/s: animals and NPC humans (they flee from it), dragons (tested at their feet), human players, corpses (cooked, as by the breath) and farm timber (once a second, as a shot's splash). Damage is credited to the dragon that lit the blaze (its kills, PvP rules: with `pvp` off a player's fire does not hurt other players); the starter itself is hurt as by the world. **Fire dragons shrug off 80 %** of wildfire (`DragonDef.fire_resist`; breath in the face is not softened). Eggs are not hurt (a fire dragon's breath warms them).

**Water.** A watering breath (the water jet, `plant_effect = water`) puts out every fire in its cone; a watering shot puts out fires round where it lands. A doused plant is not burnt.

**As built.** `FireRules` (numbers, chances, touch test, flame layout), `FireSpot` (one fire), `FireField` (server: fires, blazes, burnt plants, spatial hash): all plain classes, unit-tested (`test_fire_field`). `FireService` (Session/Fires) runs the field 4 times a second on the server, does the damage pass, and sends each client the fires and burnt plants within 800 m when they changed (and every 5 s while any exist; protocol 33). `FireView` draws them. **Fire light at night** (owner request 2026-11-27, "fire should illuminate its surrounding area when it is dark"): `FireLightRules` (plain, `test_fire_light_rules`) groups fires within 10 m into one light at their weighted middle and lights only the 8 clusters nearest the camera within 160 m; `FireView` keeps a pool of 8 shadowless OmniLight3Ds, re-picks them 4 times a second, flickers them each frame, and scales their energy by darkness (1 − `WorldClock.daylight()`), so by day they are off. A blaze of hundreds of flames costs at most 8 lights.

**Performance.**
- A fire looks up the plants it can light **once**, when it is lit (`FloraFinder.within`, now only the scatter cells the circle reaches), and keeps that short list; a spread pass is a few random numbers per burning plant. No per-tick plant scans.
- "Is this body in a fire?" is one lookup in an 8 m spatial hash (each fire is filed under every cell within its reach + 4 m); the damage pass is skipped entirely when nothing burns.
- Drawing: every flame of every fire is one instance of one MultiMesh (ground 4, a tree 9, a bush 3), smoke over trees another (3 puffs a tree, alpha), charred trees one per kind, felled logs another. Flames flicker, grow in and die down in the vertex shader from per-instance start and end times, so a frame costs one shader uniform; buffers are rebuilt only when the server's list changes (at most twice a second). No lights, no particles, unshaded flames. Burnt plants are hidden by scattering their FloraLayer cell again on a worker (the old cell stays drawn until then).
- Network: only fire lists (a fire is 9 values), only when changed, only within 800 m.

**Known limits.** Ancient trees do not burn (they are terrain); fires make no sound yet; a burnt tree does not fall; one that burnt down before you came near may be turned another way than it stood.

## Grass fire, rain and charred ground (owner request 2026-12-27)

Owner: "burn the environment and leave charred ground where it burned. It should burn grass and make the ground black where it burned. It must take a few days in game for it to become normal again ... Rain should put out fires but fires should be able to spread between things that can burn like trees and grass/reeds."

**Grass carries fire.** The grass is drawn on clients only, so the server works out where it grows from the biome alone (`GrassRules.point_density`: the biome's `grass_density`, its patches, none at the water's edge or on dug ground; no slope or biome-edge blend). Burning ground standing in grass (`FireSpot.fuel`, at least 8 % cover) creeps: from 2 s after it caught, once a second it may light the grass one step (2.6 m ± 15 %) away in a random direction, with chance `0.6 × grass there × (1 − rain) × (1 + 0.8 × wind along the step) × spread ratio` (`FireRules.grass_chance`; the wind is `WindField` for the seed, the grass's own wind). Not across water, up a step over 2.5 m, onto burnt grass or right next to another ground fire. A patch of burning grass burns 9 s, flames 1.1 m high, and hurts and lights plants as any burning ground. So the fire runs as a front through a meadow and dies where the grass ends; trees light the grass at their foot after 3 s of burning, and grass lights trees, bushes and reeds round it. A plant whose foot stands within burning ground's reach + 0.4 m (+ half its size) catches for sure once the ground is hot (`FireRules.GROUND_ENGULF`), so nothing stands unburnt in charred grass (owner play-test 2026-12-27: with 40 plants a blaze the grass ran on past bushes, reeds and trees that could no longer catch; the limit is now 150). A blaze burns at most **300 patches of grass** (`fire grass <n>`), besides its 150 plants; the 300 fires at once also apply. Reeds burn more readily now (flammability 0.8).

**Rain.** Once a second every fire has a chance `0.6 × rain` of going out (rain under 0.05 does nothing), where rain is `WetRules.rain_at` (the weather's rain or a storm's, none under cover); a fire put out by rain does not burn its plant down. Spreading to plants and grass is also scaled by `1 − rain`. So a shower puts a blaze out in a few seconds and a storm's lightning fires barely spread.

**Charred ground.** Burning ground chars a circle 2.2 m round where it catches; a plant that burns down chars `1.3 × its reach + 0.5` m round its foot. `FireField.scars` keeps them (x, z, radius, game seconds; a scar within 1 m of a bigger one only refreshes it; at most 8000, the oldest dropped; 4 m hash cells). Over **3 in-game days** a scar stays black for the first half and then fades, and its grass is gone for the first quarter, then grows back until 95 % (`FireRules.scar_char`, `scar_bare`); grass that has grown back past half can burn again. The burnt trees come back at the same 3 days.

**Drawing it.** The server sends each client the scars within 800 m when they change (at most every 2 s; a full resend every 30 s; `scar_sync`, protocol 39), as four floats each. `ScorchMap` (client) paints them into a 512 × 512 float texture of 2 m texels (1024 m round the camera, re-centred after 192 m): per texel the cover and cover × burn time, so the shader works out each texel's age and nothing is repainted as scars fade. Global uniforms `scorch_map`, `scorch_rect`, `scorch_time` (`scorch.gdshaderinc`): the terrain shader mixes in blotchy black ash on open ground (not cliffs or below the surface), the grass shader shrinks blades by the bare amount and darkens the ones growing back.

**Saved** (owner, 2026-12-27): the burnt and knocked-down plants and the scars go into `world.json` as `fire` (`FireField.to_save`/`from_save`: burnt plants as key, foot, scale, flora id, game time it grows back, knocked; scars as x, z, radius, game time), world format 7 (`_world_6_to_7` adds an empty one). Burning fires are not saved: a save in the middle of a fire comes back put out. Since regrowth runs on the saved world clock, a reload carries on where it stopped.

**As built.** `FireRules` (grass, rain and scar numbers and curves), `FireField` (creep, rain, scars, regrowth in game time), `FireService` (the server's ground, grass, rain and wind callables; `scar_sync`), `ScorchMap`, `scorch.gdshaderinc`; console `fire grass <n>`. Tests: `test_fire_field` (grass chance, creeping, edge of the grass, no second burn, grass limit, tree lights grass and grass lights trees, rain, scars merge and fade, scorch map painting), scenario `wildfire` (grass catches and chars, the char is painted, rain puts a fire out, burnt trees and char gone after 3 in-game days; screenshot `charred_ground`).


## Tests and scenarios

- Unit: `test_dragon_types` (every species loads, builds a mesh within the triangle budget, differs from fire where the table says), `test_ability_rules` (cone, costs, effects, projectile arc), recharge rules in `test_feed_rules`.
- Unit: `test_fire_field` (wildfire: spread, limits, burning out, regrowth, douse, the touch lookup; grass fire, rain, charred ground).
- Scenarios: `wildfire` (a fire dragon sets a forest tree and the ground alight, the fire spreads up to the blaze limit, a deer and the dragon in burning ground, burnt trees gone, a water jet puts it out; screenshots with `tools/screenshot.sh wildfire`), `dragon_types` (each species: swim/fly/dig numbers measured; screenshots of all four side by side), `ability_fire`, `ability_water`, `ability_ice`, `ability_earth` (use until empty, check effect on a spawned animal, eat the right food and see the bar rise: a portion of the species' meat and one of its plants eaten bare; fire also checks plain meat gives nothing). Each plays its own species (`const DRAGON_TYPE` in the scenario), mp test: a client's breath hurts an animal on the server and the host sees the breath.

## Play-test (owner)

Each type uses its ability, empties the bar, recharges with the right food.
