# Tail sweep (side branch `feature/tail-sweep`)

Owner request 2026-12-28: a new attack on key **Z**: the dragon whips its tail round behind it, hitting and knocking back what is behind and beside it. On the ground the same sweep **levels the ground** round the dragon for a nest; owner's pick: **cut and fill** (high ground is cut away and low ground filled in). A Flatness line in the nest report, two tail upgrades in the U menu, and an action-bar slot.

## The strike

- **Input:** action `tail` (default Z; `InputDefaults.KEYS`, a `KeyBindings.LABELS` row so it can be rebound), `DragonInput.tail`, read by `PlayerController` like bite and claw. A press (rising edge in `Dragon`) starts `tail_anim` and the predicted cooldown sweep (`ActionCooldowns.TAIL`).
- **Network:** a client sends `CombatService.request_tail()` (reliable); the server calls `tail(peer)`. Puppets see the swing through a new state flag `FLAG3_TAIL` in `DragonState`'s third flag byte (it has room; the state stays 32 bytes).
- **Server rules** (`CombatService.tail`, gated as `claw`: dead, egg, `NetPlayer.tail_ready_tick`, stamina): every creature, dragon and human that `CombatRules.tail_hits` passes takes `tail_damage`. `tail_hits` is `claw_hits` turned round: measured from the hips, the arc from straight **backward**, wide enough to take in both sides (`tail_arc` 2.0 rad each side of backward, so only the 1.1 rad cone in front is missed), reach `tail_reach`, anything within 0.5 m counts.
- **Numbers** (`DragonDef`, adult; `tail_reach` grows with the stage, `GrowthRules.LENGTHS`): `tail_damage` 14, `tail_reach` 4.5 m, `tail_arc` 2.0, `tail_stamina` 8, `tail_cooldown` 1.2 s, `tail_knock` 8 m/s. Earth's club tail hits harder (damage 20, knock 10); water's long tail reaches further (5.2 m).
- **Impact:** `Session.impact(..., AttackPose.Kind.TAIL)` for each blow that took health, so the hit-stop, flinch and camera shake work as for bites and claws (`ImpactFx` learns the tail's contact time).
- NPC dragons do not sweep yet.

## Knockback

Today only the water jet pushes (`StatusEffects` `push` from an `AbilityDef`). The sweep needs a plain push: `StatusEffects.push(dir, speed, seconds)`, the same fading knock the water jet gives, used by both.

- Speed `TailRules.knock(tail_knock, attacker size, target size)`: full on something the attacker's size or smaller, falling off for bigger targets (`× clamp(attacker / target, 0.25, 1.5)`), for 0.35 s, away from the hips, flat, with a little lift for small animals.
- **Animals** (server, `CreatureMotion`), **NPC dragons** (their effects), **players' dragons** (on the owner's machine, as the water jet: applied directly for the host's own dragon, else sent to its owner, `tail_hit` RPC with the push).
- **Humans** (NPC and players) take the damage but are not pushed yet: there is no push for a human body anywhere. The wing gust branch adds that (and a knocked-down state); the sweep will then push them too.

## Levelling (cut and fill)

A sweep **on the ground** (not flying, swimming or climbing) also levels a disc round the dragon at the height of its feet. One new terrain edit kind, `DigOp.Kind.LEVEL`:

- Same 14 bytes as a dig: `center` = the middle of the disc at the target height, `radius` = the disc's radius (`level_radius` = 0.8 × `tail_reach`, at most `DigOp.MAX_RADIUS`).
- Inside the disc (soft over its last metre) the ground becomes a flat floor at `center.y`: solid rock is **cut** from the floor up to `LEVEL_UP` (3 m) above it, and air is **filled** from the floor down to `LEVEL_DOWN` (1.5 m) under it. Outside that band nothing changes, so a sweep on a steep slope makes a shelf, and a few sweeps flatten a nest spot.
- SDF: in the band, `sdf = lerp(sdf, y − center.y, w)`, `w` = 1 inside the disc falling to 0 over its rim.
- **Order now matters.** Digs alone are a union and could be applied in any order; a fill after a dig must undo it. So:
  - `EditLog.carve` applies the ops of a cell in index order (its per-cell lists are already in index order).
  - `TerrainEdits` applies an op only after every earlier op whose box overlaps it.
  - `is_dug` (flora, grass, roads, cave decor and fire use it to hide things in holes) becomes `DigOp.covers(pos)`: in a sphere for a dig, in the cut part of the band for a level (things standing on the disc are cleared).
- **Voxels:** VoxelTool has no such shape. Per-voxel SDF writes in the op's box (about 9 × 9 × 5 voxels at full size) through `VoxelTool` reads and writes. **Spike first** (task 4): it must work on `VoxelLodTerrain` and its lower LODs.
- **Server checks:** as digging (`DigRules`: not in castles, farms or ancient trees), and the dragon stands on the ground. No extra stamina (the sweep paid). A sweep that hit something still levels.
- **Saves:** `edits.bin` format 1 → 2 (`_edits_1_to_2`, nothing to change in the bytes; an old game refuses a save with level ops instead of dropping them). **Protocol** 39 → 40 (a new op kind and the RPCs).

**Spike result (task 4, `spikes/level_write.gd`):** per-voxel `get_voxel_f`/`set_voxel_f` on the `VoxelLodTerrain` in full load mode levels the ground exactly (voxels and collision within 0.001 m of the floor; still level after a trip away). Cost about 15–25 µs a voxel, ~3–5 ms for a full-size level (~200 voxels; `TerrainEdits._level` writes only voxels that change). `VoxelTool.copy` + `paste` of a buffer was much slower (paste ~40 ms). Digging has no castle, farm or tree check today (only the world floor), so levelling has none either.

## Nest flatness

`NestSurvey.flatness`: the highest minus the lowest floor (`floor_height` on `terrain_sdf`, so edits count) at the spot and 8 points 2.5 m round it (task 5: first a 3 × 3 grid 6 m across, but its corners lie 4.2 m out, past a sweep's 3.6 m disc, so no sweep could ever make a slope flat). A point inside rock (a wall) is left out; one over a drop deeper than 4 m counts as a 4 m drop. `NestDef.flatness_max` (default 1.5 m; content per species) and a **Flatness** line in `NestRules.report` ("Flat", "A little uneven", "Too uneven: sweep it with your tail [Z]"), margin 1 m. A spot too uneven can no longer be built on, so the sweep has a use.

Existing nests are not re-judged (the report only gates building).

## Upgrades

`UpgradeDef` groups are one stat line each (`group_of` takes the first one set), so the two upgrades are two groups:

- `heavy_tail` (group `tail`): × damage and knock (`tail_damage`, `tail_knock`), +12 % a rank.
- `long_sweep` (group `sweep`): × reach and so the levelled disc (`tail_reach`), +8 % a rank.

`UpgradeRules.FIELDS` and `shown` learn both. The U menu is a flat list; they show as two more rows.

## Look

`AttackPose.Kind.TAIL` (its timing functions become a table): 0.6 s, wind-up to 0.12 s (hips and tail swing to one side, the body turns 0.3 rad the other way, head looks back), contact at 0.25 s, through to the other side. `DragonAnimator._tail` adds a yaw to each tail bone growing toward the tip from the strike's clock; the sides alternate like the claws. A puff of dirt where it levels (dig debris).

## HUD

Slot `tail` in the action bar: bite, claw, **tail**, ability circle, dig, display (`HudLayout.SLOTS`; its width comes from the slot count now), key from the InputMap, the cooldown sweep, a tail icon drawn in code (`HudIcons`).

## Console and tests

- Console `tail` (sweep now), `level [radius]` (level round the dragon), `nest` shows the flatness.
- Unit: `test_tail_rules` (arc, reach, knock by size), `test_dig_op` (level op packs, its SDF), `test_edit_log` (order: dig then level then dig), `test_nest_rules` (flatness line), `test_upgrade_rules`, the edits migration.
- Scenario `tail_sweep`: a deer behind is hit and knocked back, one in front is not; a sweep on a slope levels it and the nest report's flatness gets better; screenshots of the wind-up, contact and through, and the levelled ground. The mp test checks a puppet's sweep flag and that a level op reaches the client.

## Tasks

1. Design note (this).
2. The strike: input, pose, state flag, server hits and damage, impact, HUD slot and cooldown; scenario part.
3. Knockback: `StatusEffects.push`, animals, NPC dragons, players' dragons.
4. Levelling: spike the voxel write, `DigOp.Kind.LEVEL`, ordered edits, saves format 2, protocol 40, the server levelling on a sweep.
5. Nest flatness.
6. Upgrades, wiki, mp test; ask the owner for a full check (protocol, edit log, save format).
