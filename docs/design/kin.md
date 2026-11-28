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

## Part b — tasks

1. Patch system (`PatchDef`, `PatchField`, `PatchService`, `PatchView`, walkable ice); hooks in `AbilityService`.
2. Base effects: wet, frost, ice, knocked plants; scenario `world_effects`.
3. Hybrid effects; scenario `hybrid_effects`; wiki and `ADDING_CONTENT.md`.

## Part c — tasks

1. Targeting and the light line: action `display` becomes `target` (R); `TargetRules`, `TargetLine`; scenario `target`.
2. Radial menu and emotes: `EmoteRules`, `RadialMenu`, `EmoteService`, the mating call to the target; scenario `emote`.
3. Family orders: `OrderRules`, `HostileRules`, mate and young brains, saved orders, console `order`; scenarios `orders`, `orders_young`; mp check; full check.

## Known limits

(Filled in as built.)
