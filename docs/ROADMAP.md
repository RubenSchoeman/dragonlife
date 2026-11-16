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

**Play-test:** free-fly camera across several biomes; check caves exist and the frame rate holds. Checklist in `docs/PROGRESS.md`.

## 🟨 Phase 2 — Dragon controller (tasks done; owner play-test pending)

- [x] Procedural low-poly dragon mesh + skeleton
- [x] Procedural animation: walk, wing flap, glide, tail
- [x] WASD movement, 3rd-person camera
- [x] Head-only look when standing still
- [x] Hold Space to flap, release to glide until landing (stamina hook stubbed)
- [x] Swimming basics
- [x] All inputs as InputMap actions

**Play-test:** walk, take off, glide down a mountain, land, look around while standing. Checklist in `docs/PROGRESS.md`.

## 🟨 Phase 3 — Networking core (tasks done; owner play-test pending)

- [x] Server / client / host startup paths; singleplayer uses local server
- [x] Headless dedicated server mode
- [x] Player spawn, movement prediction and sync
- [x] Range-based replication, join/leave, late join
- [x] `tools/run_mp_test.sh` (1 server + 2 bot clients)

**Play-test:** host a game, join from a second instance, fly around each other. Checklist in `docs/PROGRESS.md`.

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

**Play-test:** get chased as a juvenile; win a fight as an adult. Checklists in `docs/PROGRESS.md`.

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

## After the base game

New features follow the same loop: design note → new numbered phase here → content via `docs/ADDING_CONTENT.md`. Save formats carry a version and migrations so old worlds keep loading.

### Backlog (unscheduled ideas)

- Steam / relay networking instead of join-by-IP
- More dragon types, biomes, weather
