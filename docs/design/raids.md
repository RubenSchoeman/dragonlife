# Raids on the nest (Phase 21)

Goal (owner request, 2026-11-16): a castle near a player's nest sends a group of humans to raid it every few days, more of them the higher the player's level. They go for the eggs and young, the mate and the player. Survivors go home. The raids stop for good when the castle is cleared.

The umbrella note `docs/design/castles.md` (decision 8) holds the shape; this note holds how Phase 21 builds it. Reused: `CastleSites`, `CastleGarrison` (`humans_left`, `is_cleared`), `GarrisonService` (spawning humans, folding them back), `HumanBrain` (fighting), `NestService` / `BuiltNest`, `BroodService` (eggs and young), `MateService` / `GuardianService` (the mate), `WorldClock` deadlines in clock seconds.

## Who raids whom (task 1, `RaidRules`)

`RaidRules` (`src/humans/raid_rules.gd`) is a plain class of static rules, unit-tested headless (rule 4). It knows nothing about the scene tree or the services.

- **Eligibility.** A nest is raided by a castle when:
  - the nest is a built nest (any owner, any state: an empty nest is still a dragon's home);
  - the castle is within the style's `CastleDef.raid_range` (both styles 1500 m, flat distance from the castle's middle to the nest);
  - the castle is held: not cleared, at least one human left (`CastleGarrison.humans_left() > 0`). A castle style without humans never raids;
  - the world's `raids` ratio is over 0.
- **One raider per nest.** Only the nearest eligible castle raids a nest (`RaidRules.raider`). With two castles in range, clearing the nearer one hands the nest to the next. One timer per nest keeps the pace at one raid every few days, never two.
- **When.** The gap to the next raid is `raid_days_min` .. `raid_days_max` in-game days (both styles 2–4), drawn from a hash of the world seed, the castle id, the nest id and the raid count (`RaidRules.gap_days`). So the same world plays out the same, and every machine could work it out (only the server does). `next_time(from, …)` = `from` + gap × the day length, in `WorldClock.seconds`.
  - The first raid on a nest counts from when the castle first finds it (it is built in range, or a raider takes over), so a new nest gets the same 2–4 days of peace.
  - The gap is not scaled by difficulty: the ratio makes raids bigger, not more often (one knob for one thing).
- **How many.** `RaidRules.group_size(level, ratio, garrison, def)`:
  - wanted = round((`raid_base` + `raid_per_level` × level) × the `raids` ratio), at least 1 while the ratio is over 0;
  - capped by the humans the castle can spare: humans left minus a home guard of ⌊humans left × `raid_keep`⌋, and at least one;
  - level = the nest owner's level; for a pair's nest the higher of the two.
  - Numbers (both styles): `raid_base` 3, `raid_per_level` 0.25, `raid_keep` 0.25. Level 1: 3; level 10: 6; level 20: 8; level 30: 11. A full fort (12 humans) sends at most 9, a castle (22) 17. Hard (×1.5) at level 10: 8; easy (×0.5) at level 1: 2.
- **Difficulty is a ratio** (rule 5): a new world ratio `raids` (easy 0.5, normal 1, hard 1.5; 0 turns raids off). World save format 4 adds it (`SaveMigrations._world_3_to_4`): a world whose ratios match the easy or hard preset gets that preset's value, any other world 1.

## Timer and warning (task 2)

- **`RaidService`** (server, `Session.raids`): one record per raided nest: `{castle id, next time, raid count}`. Once a second it finds each nest's raider (nests are few; castles are cached), starts, moves or drops the timer as the raider changes, and starts the raid when the time comes.
- **Saved** in `castles.json` under the raiding castle: `"raids": {nest id: {"next": seconds, "count": n}}` (format 3, a migration giving older castles none). A nest that no longer exists, or a castle that no longer raids it, drops its record on load.
- **Warning.** `raid_warning` in-game hours before (1 h: 50 s at the default day length) the nest's players hear a war horn from the castle's direction and get a HUD line ("A war horn sounds from the fort to the north-east. Raiders are coming to your nest."). The home marker shows a raid sign until the raid is over.

## March and attack (task 3)

- The raid party is taken from the garrison's counts in `roles()` order without the knights first (footmen, archers, riders, then knights; never catapults or spare horses), and walks out of the gate as live humans with a raid order: a target nest and a home castle. They count in the garrison as before (a death lowers its count; the cap of 60 live humans holds).
- They go straight for the nest (the creature motion handles the ground), and on reaching it attack, in order: eggs and young in the nest, then the mate, then any dragon of the nest's players near it. An egg or young is struck like a creature (`BroodService` damage); the mate as the guardian it is.
- **Going home.** When half the party is dead, or each has struck down an egg or young, or after `raid_time` (6 in-game hours) they turn for home; reaching the castle they fold back into its counts. Morale (`HumanDef.morale`) still makes single humans run.
- Killing raiders gives the usual kill XP; there is no raid bonus (the castle's `clear_xp` is the big reward).

## Off-screen raids (task 4)

- When no player is within `GarrisonService.ENTER` (600 m) of the nest at raid time, nothing is spawned. `RaidRules.settle` works it out: raid strength (the party's health × damage per second, from the `HumanDef`s) against the mate's (its species' numbers × its health share; 0 without a mate).
  - The stronger side wins; the loser's losses are drawn from the seed and the raid count. A lost fight costs the nest one egg or young (the youngest egg first) and hurts the mate; raiders lost are struck off the garrison.
  - The nest's players get a message the next time they are near, or at once when online ("Raiders came to your nest while you were away: an egg was lost").

## As built — task 4 (2026-11-19)

- `RaidService.update`: a raid with a player within `GarrisonService.ENTER` of the nest marches (task 3), else `settle_away(n, site, count)`.
- Party: `RaidRules.group_size` as for a march, roles by `party_roles` from the men not in the game (`GarrisonService.unspawned`).
- `RaidRules.human_power` (x = `max_health / (1 − armour)`, y = `bite_damage / attack_interval`), `party_power`, `mate_power` (health now; (bite + claw) / 2 per `StrikeTurn.PAUSE`), `strength` = x × y. `settle(size, raid, mate, mate_max, seed)`: the mate × `HOME_EDGE` 2, a tie is the mate's; winner's loss share 1 − √(1 − weaker / stronger); beaten party: each raider falls with `LOSER_DEATH` 0.5 (at least one); beaten mate: `MATE_HURT` 0.5 of its health, kept at `MATE_FLOOR` 0.1 of full or more. Seed: world seed, castle, nest, raid count.
- Numbers (fire mate, 100 health): 3 footmen (level 1) 3375 against 3584: the mate wins, down to ~24; the next raid wins through it (to ~12) and takes an egg.
- A won raid takes `RaidRules.victim` (lowest age, the higher id of a tie) by `BroodService.take` (its NPC goes too if it is in the game). The mate: its guardian's health if in the game, else `BuiltNest.mate["health"]`. Fallen: `GarrisonService.strike_off` (may clear the castle).
- Message `RaidRules.away_text`; kept in `BuiltNest.raid_news` (saved as `"raid_news"` when not empty) until a player of the nest is in the game (`_pass_news`, every pass). `last_settled`, `settled` for tests.
- Tests: `test_raid_settle`; scenario `raid_offline` (no mate at 700 m: the last egg taken out of the game, nobody falls, told at once; a full mate 3 km off wins hurt, a fallen footman struck off; a hurt mate loses; news kept for a nest whose player is away, saved, told when one is in).

## Console, tests, wiki (task 5)

- Console: `raid info` (the nest's raider, next time, group size), `raid now` (the next raid at once; server), `raid off` / `raid on` for the world ratio through `setting raids`. (Built: see "As built — task 5".)
- Unit test `test_raid_rules` (task 1); `test_raid_service` (task 2).
- Scenarios `raid` (a nest near a fort: horn, march, attack on an egg, survivors home; clear the fort, no more raids) and `raid_offline`. Multiplayer test: a client sees the horn, the party and the attack.
- Wiki `raids.md`, `castles.md`, `console.md`.

## As built — task 5 (2026-11-19)

- Console `raid off` / `raid on [ratio]` (`RaidCommands._switch`): the world ratio `raids` through `WorldSettings.set_text` and `Session.apply_settings`; `raid off` remembers the ratio for `raid on`. With raids off `_step_parties` turns a party out for home ("raids are off") and `step` drops every timer.
- `set_next` keeps a horn already sounded when the raid comes sooner (no second horn on `raid warn` + `raid now`).
- Balance: `HOME_EDGE` 2 → 4 (a full fire mate drives off 3–4 footmen, levels 1–5, keeping ~73 % against 3; loses to 5+ from level 6). A mate out of the game heals at `health_regen` from `"health_at"` (`MateService.keep_health`, `health_now`), so it is whole again by the next raid (≥ 2 days; 0.5 health/s fills 100 in under 4 min). Before, a hurt mate never recovered and lost every later raid.
- In-game: three footmen kill an idle adult in well under a minute (5 damage/s each); a player is expected to fight them off (the wiki says so).
- Scenario `raid` (horn, the timer's raid, a party breaks an egg, one killed, the rest home, the garrison one short; raid off/on; a party out turns home with raids off; the castle cleared: no timer from it six days on). `raid_offline` gains a healed-mate step. Multiplayer test `_raid`: BotA hears the horn (BotB does not), both see the whole party, both see the egg go, BotA told; the party goes home.
- Wiki `raids.md` (new, with the generated `raids` table: sizes by level per style and difficulty, and whether a full mate holds), `castles.md` (summary + link), `console.md`, `nests-and-family.md`, `survival.md`, `README.md`.

## Performance

- The raid party is at most 17 live humans, inside the 60 cap; the service's once-a-second pass touches only nests (a few) and their nearest castles.
- Off-screen raids cost nothing between raids.

## As built — task 1 (2026-11-19)

- `RaidRules` as above: `eligible`, `raider`, `gap_days`, `next_time`, `wanted`, `spare`, `group_size`, `level_of`.
- `CastleDef` "Raids" group: `raid_range` 1500, `raid_days_min` 2, `raid_days_max` 4, `raid_base` 3, `raid_per_level` 0.25, `raid_keep` 0.25 (checked in `problems()`).
- `WorldSettings.raids` (presets easy 0.5, normal 1, hard 1.5); world format 4 (`_world_3_to_4`).
- Tests: `test_raid_rules`, `test_world_settings`, `test_save_migrations`.

## As built — task 2 (2026-11-19)

- `RaidService` (`src/humans/raid_service.gd`, `Session.raids`): `step(now, nests, sites_near, garrison_of, ratio, seed, day_length)` is the plain part (events `found`, `dropped`, `warn`, `raid`); `server_tick` runs `update()` once a second; signal `raid_started(nest, site, count)` for task 3. The castles near each nest are cached per nest.
- The next raid counts from the time it came (not from when it was due), so a long pause brings one raid.
- Saves: `castles.json` format 3 (`_castles_2_to_3`), `"raids"` under the raiding castle; every saved claim on a nest is kept until the first pass picks the raider's.
- Warning: `CastleDef.raid_warning` (1 h); `war_horn` sound (`content/sounds/war_horn.tres`) played for each online player of the nest 150 m away in the castle's direction (`Session.cue_heard_by`); HUD line (`RaidService.warning_text`, `RaidRules.compass`: north is −Z); `BuiltNest.raid_warned` in the nest record (`PROTOCOL_VERSION` 22), the home marker red with a crossed sign and "Raid!" (`HomeMarker.raid_coming`, `RAID_ALPHA`).
- Console `raid [info|warn|now]` (`RaidCommands`; task 5 adds the rest).
- Tests: `test_raid_service`, `test_raid_rules` (warning, compass), `test_save_migrations`; scenario `raid_warning`.

## As built — task 3 (2026-11-19)

- `RaidService.march` (on each raid, after `raid_started`): only with a player within `GarrisonService.ENTER` of the nest (else nothing yet: task 4), one party per nest. Party record: {nest, castle, size, members, back, struck, start, at_nest, home, why}; `party_of(nest id)`, `describe_party` (in `raid info`).
- `GarrisonService.send_raid(site, party, nest id, nest pos, size)`: `RaidRules.party_roles` over `roles()` (no catapults, horses; free live men first, never crew), the rest spawned 3–7 m inside the gate, riders on a live free stable horse or a new one while the stable has more; a new group per party (its own morale). `fold(id, keep_raiders)` leaves raiders out when the castle folds; `home_from_raid` (a courtyard spot as home; archers too), `fold_raider` (back in the counts at once).
- `Creature.raid`, `raid_nest`, `raid_to`, `raid_home`; `CreatureSenses.raid_target`. `FaunaSim._sense_raid` picks the target (lowest `RaidRules.RANK_*`, then nearest, within `RaidRules.AREA` 60 m of the nest); otherwise a raider sees only a dragon within `HumanBrain.CLOSE`. `HumanBrain._raid`: fight the target, else march at a run (riders canter) by the gate to the nest and wait within `RaidRules.AT_NEST`; going home, march to the castle's middle.
- `RaidService.ranks` (net id → {nest id: rank}) each pass; `FaunaService` tags dragons with it, adds nest eggs as `raid_only`, and reports a raider's killing blow on an egg or young (`struck`).
- `RaidRules.turn_home` (reasons above), `raid_seconds`; `CastleDef.raid_time` 6 h, counted from arrival (2× from the start as a cap). On turning the nest's players get "The raiders turn for home[, N of M dead]."; arrived in the walls each folds back into the garrison; nobody within `GarrisonService.LEAVE` of the nest or a raider: all fold home at once. The raid sign stays while a party is out.
- Tests: `test_raid_march` (party roles, turn home, targets, march and strike, send/fold/home); scenario `raid_march` (eggs broken, home, garrison whole; a second raid attacks the dragon; one killed; the dragon leaves: folded home).
