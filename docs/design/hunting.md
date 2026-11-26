# Finding your way: home marker and hunt sense (Phase 14)

Goal: requests from play-testers. A subtle way back to the nest, and a way to
spot animals to hunt that grows with upgrades and pays for using it.

Play-test of the phase: **fly far from the nest and find the way back by the
marker; press H, see the animals around you, hunt a marked one and get the
bonus XP; buy Keen senses and see the sense last longer and reach further.**

## Home marker (task 1)

- *Home* = the player's built nest (own or shared: `NestService.nest_of`);
  without one, the species' nest (`NestSites`) while the dragon is too young
  to nest (it was born there and its mother lives there). An adult without a
  built nest has no home: no marker.
- *Look.* A small hollow diamond on the HUD at the home's place on screen,
  1.5 m above the nest, with the distance under it ("340 m") in small text.
  Semi-transparent (alpha 0.5, a dark outline so it reads on snow and sky).
  When home is behind the camera or off screen, the diamond sits on the edge
  of the screen in its direction (an inset of 40 px) and turns into a small
  arrow pointing outward.
- *Subtle.* Hidden within 30 m of home (`HomeMarker.HIDE_NEAR`), fading in
  between 30 and 60 m. Hidden while an egg or dead.
- *Option.* Options → Game: "Home marker" on/off (`GameOptions.home_marker`,
  default on).
- Plain `HomeMarker` (`src/ui/home_marker.gd`): `home_of(session)` (client
  data only: the nests list and `NestSites`, so it works on a client),
  `alpha(distance)`, `place(screen_pos, behind, size)` → where to draw and
  whether it is an edge arrow. Drawn by `Hud`.
- Console `home` prints where home is and how far.
- Tests: `test_home_marker` (alpha by distance, edge placement in front and
  behind, distance text). Scenario `home_marker` (a nest built, flown off
  200 m: marker shown at the nest's screen spot; turned away: on the edge;
  back at the nest: hidden; screenshots `far`, `edge`).

**As built (task 1).** `HomeMarker` (`src/ui/home_marker.gd`), `Hud.home_spot` /
`_draw_home` (a hollow diamond, or an arrow on the edge; the distance under it,
above it on the bottom edge), `GameOptions.home_marker` (`[game] home_marker`
in the options file; no version change: a missing value is on), Options →
General "Home marker", console `home`. On a small screen the edge inset
shrinks to a quarter of the shorter side. Scenario `home_marker` (16 checks).

**Owner request 2026-11-26.** The marker is only a green translucent circle
(`HomeMarker.COLOR`, `RADIUS` 8 px, `ALPHA` 0.55), at every distance (no
longer hidden near the nest), on the nest or on the screen's edge toward it;
no diamond, arrow, distance text or red raid sign (the raid's horn and HUD
line still warn). `alpha(distance)` is constant; `home_spot` still reports
`raid`. The option still turns it off.

## Hunt sense (task 2)

- New action `hunt` (default key **H**). A press starts the hunt sense for
  `hunt_seconds`; then it rests `hunt_cooldown` seconds before it can be used
  again. It costs no stamina. Eggs cannot use it; everyone else can (a
  hatchling hunting beetles is fine).
- While it lasts, every animal within `hunt_range` of the dragon, and every
  NPC dragon that is not the player's family (mate, eggs, young), is drawn
  with a glowing rim seen through terrain and trees: warm amber for animals,
  red for dragons. It pulses gently and fades out over the last second.
  Animals that come into range while it lasts light up too; those that leave
  it go dark.
- *Numbers* (`DragonDef`, every species alike for now): `hunt_seconds` 6,
  `hunt_range` 70 m, `hunt_cooldown` 20 s. Not scaled by the growth stage.
- *Who decides.* The client starts its own sense at once (it knows its
  numbers: its upgrades are sent to it) and asks the server (`request_hunt`).
  The server keeps the same window per player in `HuntService`
  (`Session.hunting`) and refuses a press during the cooldown (the client
  shows the refusal: "Your senses need rest (12 s)"). The highlight is only
  drawn; nothing about it is sent to other players.
- *HUD.* While it lasts: "Hunting" with a thin bar emptying under the vitals;
  during the rest a dim "Hunt sense in 12 s" line.
- *Look.* One shared `ShaderMaterial` per colour set as `material_overlay`
  on each lit `CreatureView` part / NPC dragon's mesh: unshaded, additive,
  fresnel rim, `depth_test_disabled`, a `fade` uniform. Cheap: no extra
  pass on anything not lit.
- Plain `HuntRules` (`src/progression/hunt_rules.gd`): `refusal`, `state`
  (active / resting / ready and seconds), `in_range`, `glow` (pulse and fade
  0..1 at a time into the sense).
- Console `hunt` (start it now, ignoring the rest), `hunt status`.
- Tests: `test_hunt_rules`. Scenario `hunt_sense` (press H: animals within
  range lit, one beyond not; lit ones dark after the time; a second press in
  the rest refused; screenshot `lit`).

**As built (task 2).** `HuntRules` (`src/progression/hunt_rules.gd`:
`refusal`, `rest_until`, `active`, `in_range`, `glow`, `is_family`),
`HuntService` (`Session/Hunting`, `Session.hunting`; RPCs `request_hunt`,
`hunt_answer`; protocol 19), `DragonDef.hunt_seconds` / `hunt_range` /
`hunt_cooldown`, action `hunt` (H, "Hunt sense" in Controls),
`DragonInput.hunt`, `CreatureView.set_overlay` / `lying`. The first try of
the glow (an additive rim) could not be seen on a sunny meadow; it is now a
see-through amber (red for dragons) silhouette, mixed at 55–100 % with a
pale rim (owner request 2026-11-26: no HUD marks over lit things; the
chevrons are gone, the glow alone shows them). The HUD's "Hunting" bar sits
under the XP bar; "Hunt sense in 12 s" while it rests. Lit things are
looked for 4 times a second. A refusal shows as a HUD line (NestService's
message lines). Console `hunt [status]`. Tests: `test_hunt_rules` (5),
scenario `hunt_sense` (8 checks headless, 12 with a screen; screenshot `lit`).

**Owner request 2026-11-26: stop it, and it charges back.** A press of H
while the sense is on stops it (`HuntService.stop_local`, RPC
`request_stop_hunt`, server `stop`; protocol 32). The sense is now a charge
(`HuntRules.charge`): it drains while on; off, it refills at
`refill_rate` = `hunt_seconds / hunt_cooldown` (a full sense in 20 s), from
whatever was left when it stopped. A sense may start once `MIN_START` (a
quarter) is back, and lasts as long as the charge it starts with. The
server keeps {started, seconds, reach, left, since} per player; the client
works out the same. HUD: "Hunting (H: stop)" with the charge emptying; off,
a dim bar charging back ("Hunt sense in 5 s" until a quarter is back).
Console `hunt` still starts a full sense at once. Tests: `test_hunt_rules`,
scenario `hunt_sense` (stop, charge back, start with less, empty refused).

## Keen senses upgrade (task 3)

- New upgrade group `senses`: `hunt_seconds` and `hunt_range` (`UpgradeRules.FIELDS`).
- `content/upgrades/keen_senses.tres`: "Keen senses", +20 % per rank, 5
  ranks, 1 point, level 1. At rank 5: 12 s and 140 m.
- Upgrade screen: "Hunt sense reach (m)" now → next.
- Tests: `test_upgrade_rules` (+1). Scenario `hunt_sense` (+3: a rank
  lengthens and widens the next sense, here and on the server).

**As built (task 3).** `UpgradeDef.senses`, group `senses` in
`UpgradeDef.GROUPS` and `UpgradeRules.FIELDS` (`hunt_seconds`,
`hunt_range`), `content/upgrades/keen_senses.tres`. The upgrade screen
shows the reach only (one number per upgrade); the description names the
time. No save change (ranks are saved by id). The `upgrade` scenario was
left alone: its checks count points.

## Hunting XP (task 4)

- An animal **marked** by the player's hunt sense (lit at any time while it
  lasted) and killed by that player within `HuntRules.MARK_KEEP` (120 s)
  after the sense ended gives `LevellingDef.hunt_xp_factor` (×2) the kill
  XP, with the line "hunted a deer". Other kills are unchanged.
- The server marks: `HuntService` scans the animals within range of each
  hunting player twice a second (`FaunaSim.creatures`), keeping
  id → expiry. `FaunaService` asks `HuntService.take_mark(peer, id)` on a
  kill.
- Tests: `test_hunt_rules` (+ marks), `test_level_rules` (+1). Scenario
  `hunt_sense` (+ a marked kill pays double, an unmarked one single).

**As built (task 4).** `LevellingDef.hunt_xp_factor` (2), `LevelRules.hunt_kill_xp`,
`HuntRules.MARK_KEEP` / `mark_until` / `marked`, `HuntService.marks`,
`server_scan` (twice a second while anyone hunts, and at once when a sense
starts), `take_mark`, `peer_of_dragon`; `FaunaService` asks on a kill
("hunted a rabbit"). Tests: `test_hunt_rules` (+2), scenario `hunt_sense`
(+5: a marked rabbit pays double, a rabbit met after the sense single).

## Not done

- No sound for the sense. Other players and their dragons are not lit.
- The marker shows one home; no way-points of the player's own.
