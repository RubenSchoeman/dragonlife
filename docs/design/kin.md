# Dragon kin (Phase 31)

Owner request (2026-11-28):

1. All species of dragons can breed together.
2. The young of two species get an ability that combines the parents' abilities (fire + water = steam).
3. Every dragon ability changes the world around it, as fire breath starts fires.
4. R targets the living thing nearest the crosshair, with a thin translucent light line from the dragon's head to it. Holding R opens a radial menu of emotes to talk to the targeted dragon.
   - Unknown dragons: a mating call.
   - Family and partner dragons: follow/stay, go home, attack hostiles, and the same three for all family.
5. Every emote works.

Owner choices (2026-11-28):
- the elemental hybrid set below;
- a dying player may carry on as any young, hybrids included;
- the base effects below;
- orders are saved.

The phase has three parts, each its own session: **a** breeding and hybrids, **b** world effects, **c** targeting, emotes and orders. Trade, building and barracks move to Phases 32–34.

## Decisions

1. **A hybrid is a body species plus two elements, not a new species.**
   - Every dragon keeps one body species (`DragonDef`): look, stats, nest, foods, mother.
   - It also carries one or two **elements** (`Dragon.elements`). Each species has one (`DragonDef.element`: fire, water, ice, earth).
   - One element means the species' own ability. Two elements means the hybrid's ability.
   - The start menu, seeded nests, wild territories and nest spacing keep using the four species unchanged. Hybrids come only from breeding.
2. **Hybrids are content.** `content/hybrids/<id>.tres` (`HybridDef`) has `elements` (two), `ability` and a colour tint. The registry checks that each pair is named at most once and the ability exists. A new element pair is a file, not code.

   | Elements | Hybrid | Ability | World effect (part b) |
   |---|---|---|---|
   | fire + water | Steam | `steam_breath` (breath: scald, slow) | a steam cloud that hangs: douses fire, hides what is inside |
   | fire + earth | Magma | `magma_spit` (lobbed, burns, crater) | a lava pool that burns and lights plants round it |
   | fire + ice | Lightning | `lightning_bolt` (fast, straight, burns) | lights the ground and the nearest tree where it strikes |
   | water + ice | Hail | `hail_breath` (breath: shards, slow) | freezes water into ice you can walk on; frosts land |
   | water + earth | Mud | `mud_spit` (lobbed, slows) | a slowing mud pool that will not burn |
   | ice + earth | Crystal | `crystal_shot` (shot, slows) | frost and crystal shards that slow and nick |

3. **Lineage** (`LineageRules`, plain).
   - Elements: a young takes one element from each parent, picked by the egg's seed. The same element gives a pure dragon; two different elements give their hybrid. A hybrid parent passes on one of its two.
   - Body: one parent's species, 50/50.
   - The other parent is the nest's mate (`n.mate`, with its `species` and `elements`) or the partner player's dragon.
4. **Any two grown dragons court and pair**, whatever their species (part a, task 1). Gift worth keeps its own-kind flavour.
5. **Heirs.** A dying player carries on as the oldest young of its nest, of any species or hybrid. The player's dragon takes the young's body species and elements: a `dragon_kind` RPC rebuilds it on every peer, and `players.json` saves `elements`.
6. **World effects (part b).** Fire keeps its own system (`FireService`). Every other effect is a **ground patch**:
   - `PatchDef` content: radius, seconds, slow, damage, burns, blocks fire, douses, on water, walkable, cloud.
   - `AbilityDef.patch` names the patch. A breath lays it where it hits the ground; a shot lays it where it lands.
   - `PatchField` is plain, with a spatial hash like `FireField`. `PatchService` runs at 4 Hz and syncs within 800 m. `PatchView` is MultiMeshes.
   - Walkable ice is a pooled flat collider on every peer, so prediction stays right.
   - Base abilities:
     - Water jet wets the ground so it will not burn, waters farm plots and regrows stripped bushes.
     - Frost breath frosts the ground (slow), puts out fire, and freezes water into walkable ice.
     - Rock spit knocks down the plants it lands on (gone 30 min, like burnt ones).
7. **Targeting (part c).**
   - Tapping R targets the living thing nearest the aim dot (`TargetRules`, using `CombatRules.aim_ray` / `aim_gap`) within 80 m: animals, NPC humans, NPC dragons, other players' dragons, human players.
   - Tapping R aimed at nothing clears the target. The target is dropped past 150 m or when it dies.
   - The target lives only on the client, which sends it with an emote.
   - The light line is a thin camera-facing ribbon (as `WingStreaks`) from the head to the target.
8. **Emotes (part c).**
   - Holding R (over 0.25 s) opens a radial menu while the target is a dragon. The mouse picks a sector; releasing R sends it.
   - The server checks the relation again (`EmoteRules`):
     - **family** is my mate, my nest's young, or my partner player;
     - **unknown** is any other dragon.
   - The mating call courts **only the target**. It replaces the old R display, and the display animation stays.
   - Players are never ordered: a family emote to a partner player is a message and an icon.
9. **Orders (part c)** are `HOME` (today's behaviour), `FOLLOW`, `STAY` (where told) or `ATTACK` (follow and fight hostiles near the owner).
   - They apply to mates and to young that can walk.
   - They are saved in the mate dict and young records (nests migration).
   - A following mate stays spawned near its owner, away from the nest.
   - Hostiles (`HostileRules`): whatever hurt the owner or family in the last 30 s, raiders, NPC humans attacking dragons, and wild dragons attacking family. The owner's target comes first.

## Part a — tasks

1. Cross-species courtship and pairing: drop every same-species check; texts; tests; scenario `courtship_wild` courts another species.
2. Lineage:
   - `DragonDef.element`;
   - `LineageRules`;
   - eggs take species and elements from both parents;
   - young records and mates carry `elements` (nests migration);
   - young's needs, warmth and diet read the young's own species;
   - family no longer means same species.
3. Hybrid abilities and look:
   - `HybridDef` and six hybrids;
   - six abilities;
   - `Dragon.elements` picks the ability;
   - tint;
   - `spawn_dragon` carries elements (protocol 34);
   - console `hybrid`;
   - scenario `hybrid`.
4. Heirs of any kind: `dragon_kind` RPC, players save `elements` (migration), scenario `heir_hybrid`, mp check.

## Part b — plan

- **`PatchDef`** (`content/patches/<id>.tres`, registry category `patches`):
  - `radius` (m), `seconds`, `height` (m over its foot that is "in" it; a cloud is tall);
  - `slow` (speed factor for what walks or swims in it, 1 = none), `damage_per_second`, `burns` (sets what is in it burning, as a wildfire);
  - `blocks_fire` (no fire catches in it), `douses` (puts out fires where it is laid), `clears` (patch ids it removes where laid: lava clears ice);
  - `walkable` (a solid floor at sea level: ice), `look` (`disc`, `ice`, `cloud`), `color`.
- **`AbilityDef.patch`** is laid where the ability meets land, **`AbilityDef.water_patch`** where it meets water (frost: frost on land, ice on water). Either may be empty.
  - A breath lays one where its cone's middle (or lower edge) meets the ground or the water surface, at most at the hit-pass rate (10 a second); a patch of the same kind within half its radius is fed instead (lasts longer), so a held breath paints a trail.
  - A shot lays one where it lands; over water at the surface.
- **`PatchField`** (plain, every machine): patches in an 8 m spatial hash; `lay`, `step` (expiry), `at(point)`, `slow_at`, `ice_at`, `blocks_fire`, records. At most 400; laying past the limit drops the oldest. The server's is the truth; a client rebuilds its copy from the server's records, so both run the same queries.
- **`PatchService`** (Session/Patches): 4 Hz on the server: slow, damage and burning on animals, NPC dragons, human players and dragons' feet in a patch (not flying above it); sends records within 800 m when they change (full resend every 5 s; protocol 35). Not saved (they last seconds to minutes).
- **Who moves, slows.** A player's own dragon reads the slow from its machine's copy (`World.patches`), so prediction matches the server. Animals and NPC dragons are slowed on the server through their `StatusEffects`. Human players are not slowed yet (as abilities).
- **Walkable ice**: every machine keeps a pool of 64 flat cylinder colliders (terrain layer) under the ice patches nearest its simulated bodies, top at sea level. A body over ice is not in water (`PlayerBody.submersion`). Animals do not walk on ice yet.
- **Fire**: `FireField.blocked` asks the patches whether a spot may catch (`blocks_fire`); a `douses` patch puts out fires under it when laid.
- **`PatchView`**: one MultiMesh per look (discs tilted to the ground, ice discs at sea level, cloud puffs), fading in and out in the shader; rebuilt only when the list changes.
- **Console** `patch [<id> [m ahead]] | list | clear`.

## Part b — tasks

1. Patch system (`PatchDef`, `PatchField`, `PatchService`, `PatchView`, walkable ice); hooks in `AbilityService`; content `ice` and `frost` (the abilities lay them from task 2); console `patch`; unit tests; scenario `patches` (lay ice on water and walk on it, a slowed animal, a patch that blocks fire).
2. Base effects: wet, frost, ice, knocked plants; scenario `world_effects`.
3. Hybrid effects; scenario `hybrid_effects`; wiki and `ADDING_CONTENT.md`.

## Part c — plan

- **The key.** Action `display` becomes `target` (R; label "Target / emotes"); a saved `display` binding is read as `target`. `DragonInput.target` (held) replaces the controller's `display`; `DragonInput.display` stays the courtship flag the dragon reads (scenarios and the console still set it).
- **`TargetRules`** (plain): `PICK_RANGE` 80 m, `KEEP_RANGE` 150 m, `MAX_GAP` 0.1 rad (how far off the aim dot, the body's size taken off, still counts). `pick(ray, from, centres, radii)` → the index with the smallest `CombatRules.aim_gap` within range (nearer wins a tie), or -1. `keeps(from, at, alive)`. `HOLD` 0.25 s (tap or hold).
- **`Targeting`** (node `Session/Targeting`, this machine only; nothing is sent in c1): reads the local dragon's `input.target`.
  - A press aims (`CombatRules.aim_ray` from the dragon's look, as a bite) at the candidates: animals and NPC humans (the host's own `FaunaSim`, a client's `FaunaService.last_states`; not siege engines), and `Session.bodies` (NPC dragons, other players' dragons, human players; not its own, not dead). What it finds becomes the target (`TargetRef`: `creature` or `body` + id).
  - A tap (released before `HOLD`) that found nothing clears the target. A hold keeps the old one (c2 opens the radial menu on it).
  - Each frame: the target's centre and whether it lives; dropped past 150 m, when it dies, leaves the game or is out of this machine's knowledge.
  - Until c2's mating call: a press that targets a dragon (or keeps one) also sets `input.display`, so courtship keeps working on R aimed at a dragon.
- **`TargetLine`** (MeshInstance3D, only with a screen): a thin camera-facing ribbon (as `WingStreaks`) from the dragon model's eye to the target's centre, fading toward the target; colour by kind (pale gold animal or human, pale blue dragon). Hidden in first person near the eye's own end (it starts at the nose).
- **HUD**: a small line under the crosshair names the target ("Deer, 23 m"; a dragon by its name or species).
- **Console** `target [clear | nearest]` (lists the target; `nearest` targets the nearest living thing, for play-testers).
- Scenario `target`: an aimed deer becomes the target, a tap at the sky clears it, a dragon behind is not picked until aimed at, a target walked past 150 m is dropped, a killed target is dropped, an NPC dragon target makes the display; screenshot of the line.

## Part c — tasks

1. Targeting and the light line: action `display` becomes `target` (R); `TargetRules`, `TargetLine`; scenario `target`.
2. Radial menu and emotes: `EmoteRules`, `RadialMenu`, `EmoteService`, the mating call to the target; scenario `emote`.
3. Family orders: `OrderRules`, `HostileRules`, mate and young brains, saved orders, console `order`; scenarios `orders`, `orders_young`; mp check; full check.

## As built (part a)

- *Task a1.* `CourtshipRules.can_court` checks only the stages; a follower of any species settles (`MateService._settle_followers`); "You have a mate already" looks at every wild adult; the `court` listing shows every grown wild dragon near.
- *Task a2.* `DragonDef.element` (empty = its id; the four species set it). `LineageRules.child(seed, species_a, elements_a, species_b, elements_b)`: one element from each parent (a hybrid parent passes on one, picked by the seed), the body of one parent (50/50), `kin` = the other parent's species; elements kept sorted (`combine`). `BroodService.lay(n, layer)` takes parent a from the layer (or the owner) and parent b from `n.mate` (`species`, `elements`) or the partner's dragon (as parent a when it is out of the game). Records: young `species`, `kin`, `elements`; mate `elements` (nests format 5). A young eats the young foods of its body and its kin (`NestYoung.kin`); the mate's own mother food is what `needs_of` counts; any burning breath warms eggs whose species likes it.
- *Task a3.* `HybridDef` (`content/hybrids/`, registry: two different known elements, each pair once, a dragon's ability). `HybridRules`: `find`, `ability_id`, `tint` (wings of the other element's species, body/belly/wings lean to `tint` by `tint_share`), `name_of`. `Dragon.elements`, `set_kind`, `is_hybrid`; `_grown` tints, `_refresh_ability` takes the hybrid's ability. `Session.set_dragon_kind` + `dragon_kind` RPC (protocol 34), sent after `spawn_dragon` for a hybrid. Shots now apply their `effect` to what their splash hits (magma burns, mud and crystal slow). Console `hybrid [element [element]]`. The world effects of the hybrids are part b.
- *Task a4.* `BloodlineRules.heir_index(young)` takes the oldest of any kind; `take_heir` returns the record's `species` and `elements` and `_take_over` sets them (`set_dragon_kind`, which also renews the move check). `NetPlayer.chosen` is the type asked for in `hello`; players.json keeps `dragon` (the body now), `elements` and `chosen` (format 7). Joining compares the request with `chosen` and resumes as the saved body; the owner is sent `dragon_kind` after `welcome`. A line that ends starts again as `chosen`, pure. Loading a save picks `chosen` as the dragon type.

## As built (part b)

- *Task b1.* `PatchDef` (`content/patches/`: `frost` slows ×0.6, blocks and douses fire; `ice` walkable, only on water), `PatchSpot`, `PatchField` (8 m hash, feed within half a radius, 400 cap drops the oldest, `at`/`slow_at`/`ice_at`/`blocks_fire`, records), `PatchService` (Session/Patches: `breath`, `shot_landed`, `surface_hit` finds land or the water surface, 4 Hz pass on animals, NPC dragons, dragons' feet and human players, `patch_sync` within 800 m, protocol 35), `PatchIce` (64 pooled cylinders), `PatchView` (three MultiMeshes; ice drawn opaque so the sea does not hide it). `World.patches`; `Dragon._patch_slow`; `PlayerBody.submersion` is out of water over ice; `FireField.blocked`; `StatusEffects.slow`. `AbilityDef.patch`/`water_patch` (no ability names one yet: task b2). Console `patch`. Unit test `test_patch_field`; scenario `patches`.

- *Task b2.* Content: `wet` patch (disc, 60 s, blocks and douses fire, no slow); `water_jet.patch = wet`; `frost_breath.patch = frost`, `water_patch = ice`; `rock_spit.plant_effect = knock` (new `PLANT_EFFECTS` entry). `PatchService.breath` returns where the cone met land or water (`breath_hit`; also for a watering breath with no patch); `AbilityService.water_plot` waters the farm plot there when its job is water (`FarmWork.work`, counted `plots_watered`); stripped bushes already regrew (`plant_effect` water). `FireField.knock` puts a plant in the gone-plants map (`burnt`, now `[foot, scale, id, regrow at, knocked]`): hidden from eating, climbing, sticks and fire for `BURNT_REGROW` (30 min), a fire on it goes out; `FireService.knock(at, radius)` fells the flammable plants (rocks and crystals stand) within the splash of their trunk and under their top; a dragon's `knock` shot calls it (`plants_knocked`). Gone-plant records carry the flag (protocol 36); `FireView` draws a knocked climbable tree as a bark-brown log from its foot, downhill (of four ways), along the ground. Console `fire knock [m]`. Unit tests in `test_fire_field`; scenario `world_effects` (screenshots `wet`, `frost`, `ice`, `before_knock`, `knocked`).

- *Task b3.* Content: `steam` (cloud, 20 s, douses, blocks fire, clears frost and ice, `hides`), `lava` (disc, 25 s, 10/s, burns, clears frost/ice/wet, `lights` 5 m, `glow`), `mud` (disc, 45 s, ×0.45, blocks and douses fire), `crystal` (new look `shards`: seven spikes leaning out, ×0.7, 3/s, 60 s). Abilities: steam breath lays steam on land and water; magma spit lava, steam on water; hail breath frost and ice; mud spit mud; crystal shot crystal, ice on water; lightning bolt `strikes = 10` (`FireService.strike`: the ground where it lands, not on water, and the nearest unburning plant within 10 m, a climbable tree first). `PatchDef.hides`/`lights`/`glow`; `PatchField.hides_at`, `PatchService.hides` (body middle 1 m up); `PatchService.lay` calls `FireService.light_round` for a `lights` patch (`plants_lit`); FaunaService marks dragon records `hidden` and `FaunaSim._sense` skips them beyond `PatchField.HIDE_SEEN` (4 m). `PatchView`: shards layer, emission from `glow`. No protocol change (patch records name the kind). Unit tests in `test_patch_field`, `test_fauna`; scenario `hybrid_effects` (screenshots `steam`, `mud`, `crystal`, `lava`, `lightning`).

## As built (part c)

- *Task c1.* Action `target` (R; `KeyBindings.RENAMED` reads an old `display` binding), `DragonInput.target`. `TargetRules` (`pick`, `keeps`, `is_hold`). `Targeting` (Session/Targeting): candidates are the host's `FaunaSim` creatures or a client's `FaunaService.last_states` (not siege) and `Session.bodies` (not its own, not dead); a press picks, a tap that found nothing clears, a hold keeps; dropped `far`, `dead` or `gone`; `target_centre(drawn)` reads the sim (logic) or the view (the line). Aimed at a dragon a press also sets `input.display` (until c2). `TargetLine` (only with a screen): 12-segment ribbon from `DragonModel.eye_position`, no depth test. HUD "Deer, 20 m" under the dot (`Hud.target_line`). Console `target [clear | nearest]`. Unit test `test_target_rules`, key-binding rename test; scenario `target` (screenshots `deer`, `dragon`).

## Known limits

- The start menu still asks for a type; a returning player who now plays another body picks the type it first chose to resume (it is told nothing about this on the menu).
- Hybrid young need no special nest: the nest is the builder's species'.
- Steam hides a dragon only from animals; NPC dragons and raiders see through it.
- Animals do not walk on ice; human players are not slowed by patches (as by abilities).
- Knocked-down trees are only drawn (no collider): bodies walk through the log. Knocked bushes simply vanish.
- A remote player's dragon walking on ice is accepted by the server's movement check (it moves by its own machine), but the server's own copy has no collider under remote bodies.
