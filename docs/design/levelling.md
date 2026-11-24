# Levelling (Phase 11)

Goal: what a dragon does in its life makes it stronger. Eating, hunting, surviving the days and raising young earn experience (XP); XP gives levels; each level gives a point to spend on an upgrade (health, stamina, dig power, melee damage, the ability, lower hunger and thirst). Growing up (Phase 8) stays the big change in a life; levels are the smaller one the player chooses.

Play-test of the phase: **earn a level, spend points, feel the difference.**

All numbers are data (rule 3) and every effect is a ratio on the dragon's numbers (rule 5). The rules are plain classes in `src/progression/` (rule 4). Everything is decided by the server (rule 1); the owner's client holds a copy for its HUD and the upgrade screen.

## Experience (task 1)

**The numbers** are one `LevellingDef` (`content/levelling/default.tres`, registry kind `levelling`, id `default`; `LevelRules.def()` reads it, a code default when the file is missing):

| Field | First guess | Meaning |
|---|---|---|
| `xp_per_food` | 0.25 | XP per point of food that went into the food bar (water, energy and food eaten while full give none) |
| `xp_per_kg` | 0.5 (was 0.25 until task 4) | XP for killing an animal, per kg of its mass (rabbit 2.5 kg → 1.25, deer 80 kg → 40, boar 90 kg → 45) |
| `xp_min_kill` | 1 | Least XP for any kill |
| `xp_max_kill` | 50 | Most XP for one animal (before the hunt and human factors; Phase 18, the 350 kg horse) |
| `xp_dragon_kill` | 80 | XP for killing another dragon (NPC or player), × the victim's stage `size` (an adult 80, a juvenile 40) |
| `xp_per_day` | 20 | XP for each whole in-game day of age reached while alive |
| `xp_stage` | 30 (Phase 13 balance pass) | XP for growing into each new stage, hatching too (a new player's first level came ~40 real minutes in; now ~21) |
| `xp_hatch` | 25 | XP to each parent in the game when an egg of its nest hatches |
| `xp_raised` | 150 | XP to each parent in the game when a young of its nest grows up and leaves |
| `level_base`, `level_power` | 60, 1.5 | Total XP for level L: `level_base × (L − 1)^level_power` (L2 60, L3 170, L4 312, L5 480, L10 1620) |
| `max_level` | 30 | No levels after this (XP still counts) |
| `points_per_level` | 1 | Upgrade points each level gives (task 2) |
| `heir_share` | 0.25 | Share of its XP a dragon passes to the young it lives on as (bloodline) |

A day costs about 70 food standing still, so a quiet day brings ~20 (days) + ~20 (eating) XP, a hunting day 80 or more. A dragon becomes adult on day 9 at about level 5. First guesses, to be tuned by the balance test (task 4) and the play-test.

**Who earns.** Players' dragons only (NPC dragons have no XP). An egg earns only by days. The world ratio **`xp_gain`** (new in `WorldSettings.RATIOS`, default 1, presets leave it alone; creative mode does not change it) multiplies every gain: 0 turns levelling off.

**Where it comes from** (server):

- *Eating*: `FeedRules.take_in` returns the food the bar took; `Session._feed` gives `xp_per_food` × that (food items and plants alike).
- *Hunting*: the `died` event of `FaunaService` carries the killer (`-net_id` of a dragon, also for kills by bite, claw, ability, burning or a dropped fish); a player's dragon gets the kill XP. Kills by animals give nothing.
- *Dragons*: `CombatService.hurt_dragon` with a player's dragon as attacker and a target that dies (wild dragon, mate, young, another player). Family can not be hurt anyway.
- *Days*: `Session._grow` gives `xp_per_day` for every whole day crossed by the dragon's age (the `age`/`grow` commands set the age without XP).
- *Young*: `BroodService._grow` gives `xp_hatch` / `xp_raised` to every owner of the nest (owner and partner) who is in the game.

**The record.** `Experience` (plain, `Dragon.experience`): `xp` (total this life) and `upgrades` (id → rank, used from task 2). `LevelRules` (plain, static): `level_for(xp)`, `xp_for_level(L)`, `progress(xp)` (0..1 to the next level), `points(xp)`, and the source amounts (`food_xp`, `kill_xp(mass)`, `dragon_kill_xp(size)`, `days_crossed(old_age, new_age)`). `Session.give_xp(player, amount, why)` applies `xp_gain`, adds it, and on a new level prints `[xp]` and tells the owner on the HUD ("Level 3! You have 1 new upgrade point.") through `NestService.tell`, added under any lines already shown (a young raised and a level often come together).

**A new life.** A new line (a fresh egg) starts with 0 XP; a dragon that lives on as its young starts with `heir_share` of the parent's XP (upgrades are not inherited: the heir spends its points again). Phase 8's `make_egg` (console `egg`) is a new life too.

**Network.** The owner's client gets its XP with a reliable `player_xp(xp)` sent with the vitals cadence when it has changed (and at once on a level and on joining). Other players see nothing of it. Protocol 16.

**HUD.** A thin XP bar under the vitals bars, labelled "Level n" (full and "Level n (max)" at the last level); none for an egg.

**Save.** `players.json` format 5: each player carries `xp` and `upgrades` (migration: 0 and `{}`). An heir saved dead gets its share when it joins.

**Console.** `xp` (level, XP, to the next level, points), `xp add <n>` and `xp set <n>` (server; `add` goes through `give_xp` and the ratio, `set` does not).

**Tests.** `test_level_rules` (curve, levels, progress, max level, source amounts, days crossed, heir share), `test_save_migrations` (players 4 → 5), `test_world_settings` sees the new ratio; scenario `xp` (eat, kill an animal, a day passes, a level is reached, `xp_gain` 0 gives nothing, a new life starts at 0).

## Upgrades as data (task 2)

An `UpgradeDef` (`content/upgrades/<id>.tres`, registry kind `upgrades`): `id`, `display_name`, `description`, `max_rank`, `cost` (points per rank), `min_level`, and per-rank ratio changes on the same groups a growth stage scales (`GrowthRules`): `health`, `stamina`, `dig`, `strength` (bite and claw damage only, not carrying), `ability` (damage and effect), `hunger` (food and water drain; negative). First set: Tough hide (+10 % health per rank, 5 ranks), Endurance (+10 % stamina), Strong claws (+10 % bite and claw damage), Digger (+15 % dig rate), Inner fire (+10 % ability, the species' breath or spit), Lean body (−6 % food and water drain). A species may lack an ability: the ability upgrade is refused for a dragon with none.

`UpgradeRules.apply(def, ranks)` scales a grown def after `GrowthRules.grown_def` (`Dragon._regrow` used by `set_stage` and on buying), so every system that reads `dragon.def` follows. Buying: `request_upgrade(id)` → server checks points, rank and level, raises the rank, recomputes the def and vitals (`Vitals.resize`, bars keep their share), sends the ranks to the owner (`player_upgrades`) so its movement and HUD use the same def. Console `upgrade [id]`, `upgrade reset` (server). Saved in `upgrades`. Tests: `test_upgrade_rules`, content check, scenario `upgrade` (more health and damage after buying, a dig is faster, saved and loaded).

*As built:* the groups and the exact numbers each scales are `UpgradeRules.FIELDS` (health: `max_health`, `health_regen`; stamina: `max_stamina`, `stamina_regen`, `glide_stamina_regen`; dig: `dig_rate`; strength: `bite_damage`, `claw_damage`; hunger: `food_drain`, `water_drain`; ability: `damage`, `damage_per_second`, `effect_strength`). Ranks of one group add up; no group goes under 0.1. `Dragon.regrow()` recomputes `def`, `ability`, the bars (keeping shares) and is used by `set_stage` too; the server also renews the player's move check. A client buys with `request_upgrade(id)` and hears the answer as a HUD line; the owner gets `player_upgrades(ranks)` (protocol 17). Dying with no young, a new egg and living on as a young all start with no ranks. The scenario measures digging at the server's rate gate (a bite asked for every tick at fresh ground), since a held dig key is slowed more by the terrain's collision catching up than by the rate.

## The upgrade screen (task 3)

Action `upgrades` (default key **U**, InputMap). A panel (Godot `Control`s, drawn in code): level, XP bar, points to spend, one row per upgrade: name, description, rank pips, cost, "now → next" of the number it changes, and a buy button (greyed with the reason when it cannot be bought). The mouse is freed while it is open; the game does not pause (multiplayer). A level-up line on the HUD says to press U. Scenario `upgrade_screen` with screenshots.

*As built:* `UpgradeScreen` (`src/ui/upgrade_screen.gd`, a CanvasLayer of Controls, centred). The "now → next" number per group is `UpgradeRules.shown` / `preview` (health, stamina, bites a second, bite damage, food a minute, the ability's damage a second, else its damage, else its effect). Being short of points greys every button (the reason in the tooltip; the points line says 0), but only a reason about the upgrade itself is written under its row (`UpgradeRules.blocked`: last rank, level, no ability), so the panel stays short. The rows scroll when the screen is too low for them. Buying goes through `Session.ask_upgrade` (server: at once, the answer on the panel; client: `request_upgrade`, the answer as a HUD line). Esc or the key closes it; while it is open a click does not capture the mouse. The level-up line reads "Level n! You have 1 new upgrade point: press U to spend it." (`InputDefaults.key_name`, so a rebound key is named).

## Bloodline, multiplayer, balance (task 4)

The heir's share checked end to end (scenario `bloodline` extended), XP and buying from a client in the multiplayer test, `test_levelling_balance` (levels reached by the adult day from typical eating and hunting for each species; no upgrade makes a juvenile beat an adult), tuning, docs (`ADDING_CONTENT.md`: adding an upgrade).

*As built:* scenario `bloodline` now levels the parent (1700 XP) and buys an upgrade before it dies: the hatchling it lives on as has 25 % of the XP, no ranks and a plain hatchling's health; the save keeps the hatchling's XP and the egg it lives on as after loading has 25 % of that; a new line starts at 0. The multiplayer test gives BotA level 3 on the server: its client gets the XP and the level line (BotB hears nothing), buys two ranks of tough hide through `Session.ask_upgrade` (the screen's path), a third buy is refused for points, and the client has the server's ranks, health and bar; BotB living on as the egg keeps its share on its client, and a new line has 0 there. `test_levelling_balance` (unit, content check) sums a typical life per species: drain × 1.3, the mother's food until the adolescent stage, then deer for all its food. Tuning: `xp_per_kg` 0.25 → 0.5, so a hunter is level 5 on the adult day (ice 4), a quiet one level 3, a hunting adult ~90–100 XP a day (level 10 some 11–14 days after the adult day). Fight power (health × best hit) of a juvenile with every rank stays under 75 % of a plain adult's; an adolescent with a typical life's points under a plain adult's (a much-levelled heir that grows to an adolescent can pass a plain adult: accepted, it is nearly grown).

## Level 100 and upgrade tiers (owner request, 2026-11-24)

`max_level` 100 (the curve is unchanged: level 100 is 59 102 XP, about 280 in-game days for a hunting adult). An upgrade's `max_rank` (5) is now one **tier**; `LevellingDef.upgrade_tiers` (20) tiers can be bought, so `UpgradeRules.rank_cap` = 100 ranks and all 99 points of level 100 fit in one upgrade. A rank of tier t counts 1 / (1 + `tier_falloff` × t) first-tier ranks (`tier_falloff` 0.25; `UpgradeRules.weight`: 100 ranks are worth ~38, tough hide ×4.8 health, digger ×6.7). *Changed after the owner's play-test the same day:* the first version (each tier 0.6 × the tier before, and the 0.1 floor on the drains) flattened out by tier 8, so points still went in with no effect. Now growth never stops; a lowering group (hunger, zoom) adds up in the first tier and then divides by 1 + |per rank| × the later ranks' weight, so it keeps falling toward 0 without reaching it (lean body ×0.23 with every point). Every rank changes its number by at least 0.3 % (`test_every_rank_keeps_adding`), and the screen shows extra decimals when a step is too small for the usual rounding (`UpgradeScreen.now_next`). The screen's pips (`UpgradeRules.pips`, a RichTextLabel) light the five of a tier in its colour over the full colour of the tier before (rank 6: one orange, four green); `UpgradeScreen.TIER_COLORS` has one colour per tier (green, orange, red, purple, blue, …); the tooltip gives rank and tier. Ranks are saved and sent as before (no format change). Tests: `test_upgrade_rules` (weight, pips, cap, every point fits in one upgrade), scenario `upgrade_screen` (level 100, rank 6 colours, all points into strong claws, screenshots `tier2`, `all_in_one`).

## Tough hide grows the dragon (owner request, 2026-11-24)

A new upgrade group `size` (`UpgradeDef.size`, per rank) scales every length and reach in `GrowthRules.LENGTHS` and `HEAD` and the model, as a stage's `size` does, after the stage (`UpgradeRules.apply`). Tough hide has `size` 0.03: five ranks +15 %, all 99 points ~+37 % (tiers count less). `Dragon.size()` is now the grown model scale over the species' (stage × upgrades), so the camera, sounds, the aim ray and the corpse's meat follow; kill XP still uses the stage's size. `Dragon.regrow()` rebuilds the collision capsule and model when the size changed; the server renews the move check. Other peers learn a player's ranks with the reliable `dragon_ranks(id, ranks)` (sent to all on a change and after `spawn_dragon`; protocol 30) and draw it at its size. The upgrade row shows "Size ×now → ×next". Tests: `test_upgrade_rules` (size scales lengths, not speeds; `Dragon.size`), scenario `upgrade` (bigger dragon and capsule), mp test (BotB sees BotA's dragon at the server's size).

## Tasks

1. Experience: `LevellingDef` content, `LevelRules`, `Experience`, XP from eating, hunting, dragons, days and young, `xp_gain` ratio, the HUD bar, `player_xp`, players format 5, console `xp`, scenario `xp`.
2. Upgrades as data: `UpgradeDef` content, `UpgradeRules`, buying on the server, ranks to the owner, saved, console `upgrade`, scenario `upgrade`.
3. The upgrade screen: action `upgrades` (U), the panel, the level-up hint, scenario with screenshots.
4. Bloodline inheritance, multiplayer test, balance test, tuning, docs.
