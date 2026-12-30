# Wing gust (side branch `feature/wing-gust`)

Owner request 2026-12-28: a new move on key **V**: one big downstroke of the wings that blows a cone of wind in front of the dragon, **knocking smaller creatures, humans and riders back and down** (a new knocked-down state). Human players are pushed too (there was no push for a human body anywhere), and the tail sweep then pushes them as well. Two gust upgrades in the U menu and an action-bar slot. Scenario `wing_gust`.

It is a crowd-control move, not a damage move: it does **no damage** (a thrown rider still takes its fall). Its worth is the seconds a knocked-down knight, archer or wolf cannot fight back, and riders unhorsed.

## The gust

- **Input:** action `gust` (default V; `InputDefaults.KEYS`, a `KeyBindings.LABELS` row), `DragonInput.gust`, read by `PlayerController` like the tail. A press starts `Dragon.gust_anim` and the predicted cooldown (`ActionCooldowns.GUST`) when the cooldown accepts it.
- **Network:** `CombatService.request_gust()` (reliable) → `gust(peer)` on the server. Puppets see it through `DragonState.FLAG3_GUST` (third flag byte, bit 2; the state stays 32 bytes).
- **Server rules** (`CombatService.gust`, gated as `tail`: dead, egg, `NetPlayer.gust_ready_tick`, stamina). On the ground, in the air or swimming at the surface; not climbing (the wings hold on).
- **The cone** (`GustRules`, plain): from the chest, along the facing, pitched down `PITCH_GROUND` 0.25 rad (`PITCH_AIR` 0.7 rad in the air, so a flier blows what is under and ahead of it). A target is in it when its flat bearing is within `gust_arc` of the facing and its height within `VERTICAL` (0.7 rad) of the axis' pitch, both widened by its own size, and its near side within `gust_reach`; anything within 1 m of the chest counts. (Task 2: a plain round cone missed a big dragon standing close, its middle well over the chest's line.)
- **Strength by distance and size:** knock speed `gust_knock × falloff × size`. `falloff` = 1 at the chest down to `FAR` (0.5) at the reach; `size` = `clamp(attacker / target, 0.25, 1.5)` as `TailRules.knock`. Direction: away from the chest, flat, with `LIFT` (0.3) up for targets under half the attacker's size. Push lasts `GustRules.KNOCK_SECONDS` (0.5 s).
- **Knocked down:** a target under `DOWN_SHARE` (0.75) of the attacker's size (the radii blows aim at) is also knocked down for `gust_down` seconds × falloff (at least 0.8 s). Bigger ones are only pushed. An adult (radius 1.2) floors men, wolves, deer and cows, not most horses (0.92; a small one may go down); a newly hatched dragon floors nothing but rabbits and chickens. Dragons are never knocked down, only pushed (see below). (Task 3: 0.6 left a deer standing: animal radii are length × 0.4, so a deer is 0.72 and a cow 0.8.)
- **Numbers** (`DragonDef`, adult; `gust_reach` grows with the stage like `tail_reach`, `GrowthRules.LENGTHS`): `gust_reach` 9 m, `gust_arc` 0.55 rad, `gust_knock` 12 m/s, `gust_down` 2.0 s, `gust_stamina` 15, `gust_cooldown` 5 s. Species: none differ for now (no air dragon yet); ice's slight build changes nothing.

## Who it moves

| Target | Pushed | Knocked down |
|---|---|---|
| Animals (`Creature`, not fish, not held) | `effects.push` (exists) | yes if small enough |
| NPC humans on foot (creatures with `FaunaDef.HUMAN`) | `effects.push` | yes if small enough (always for an adult) |
| NPC riders (the rider or its horse in the gust) | — | **thrown**: `FaunaSim.throw_rider` (`MountRules.unlink`: the horse goes wild and bolts), the rider dropped beside the horse, hurt by `MountRules.thrown_damage` (10 % of its health, 20 % at a gallop; armour takes its share), pushed, knocked down |
| NPC dragons, players' dragons | yes, as the tail (`_knock_dragon`) | never (they are pushed only) |
| Human players on foot | **new**: pushed on the owner's machine | yes (new) |
| Human players riding | **thrown** (`RideService.throw` with no dead horse: `unhorse`, the horse goes back as a wild creature that bolts), then pushed and knocked down | yes |

### Knocked down: animals and NPC humans

- `StatusEffects.knock_down(seconds)` (the longer of this and one already on), `down_left`, flag `DOWN` (4) in `flags()`, so it reaches every client in `CreatureState.effects` with no format change.
- While down: the brain does not think, the creature does not walk (`CreatureMotion` moves it by the push only), it does not attack, shoot or charge (`FaunaSim` skips its brain and strikes). When it gets up the brain carries on (a prey animal then flees). `StatusEffects.TINT` keeps DOWN out of the tint.
- Look: `CreatureView.lying()` also when the DOWN flag is set (the dead pose: on its side for animals, on its back for humans), blending up again as the flag clears.

### Pushed and knocked down: human players

Human bodies have no `StatusEffects` and are moved by their owner (client-predicted). So:

- `HumanMotion.push(velocity, seconds)` (the same fading push) and `HumanMotion.down_left`: while down the motion takes no input (it slides with the push and falls), cannot jump, attack, block, switch or climb.
- `CombatService.knock_body` sends `gust_hit(velocity, seconds, down)` to the body's owner (the host's own body directly), as `tail_hit` does for dragons. The server keeps the knocked-down time in the player's server-side `NetPlayer.effects` (`StatusEffects.knock_down`, stepped with its burning), so `WeaponService.apply` refuses everything but letting go meanwhile, and `NetPlayer.push_slack`/`push_slack_until` add the push's speed to the move check's `wind_slack` for its time + 0.5 s.
- Puppets: `DragonState.FLAG3_DOWN` (bit 3) on the human's state → its `CreatureView` lies down.
- **Tail sweep:** now pushes human players too (no knock-down), through the same `gust_hit` RPC with `down` 0.
- Riding: the gust throws the rider before the push: `RideService.unhorse` (`dismount(player, true)`: the horse goes back among the animals untamed and bolts; the fall hurts by `RideRules.throw_damage` at the riding speed, nothing from a standing horse).
- HUD: status chip `down` ("Knocked down", icon `fallen`) from the local motion's time left.

## Look and sound

- `AttackPose.Kind.GUST`: 0.8 s; wind-up to 0.3 s (wings raised high and spread, the body rears 0.25 rad, head up), the downstroke contact at 0.4 s (wings swept down past level, body pitched forward), back to rest by 0.8 s. `DragonAnimator._gust` drives the wing joints (the display's raised wings to the flap's low stroke) and the body pitch from the strike's clock. In flight it replaces a flap beat.
- `GustFx` (every machine, from the flag): one `GPUParticles3D` burst of dust and leaves along the cone at the contact time (40 particles, 0.6 s); nothing on a headless server.
- Sound: `gust_whoosh` (synthesised, as the swipe).
- The camera shakes a little for the gusting player; knocked-down players' cameras shake (`DragonCamera.add_trauma` for the human camera too if it has one; else nothing).

## HUD

Slot `gust` in the action bar after the tail: bite, claw, tail, **gust**, ability circle, dig, display. Icon `wings` drawn in code (`HudIcons`), key from the InputMap, the cooldown sweep. Status chip **Knocked down** on a human player's HUD while down.

## Upgrades

As the tail, one stat line per group:

- `storm_wings` (group `gust`): × `gust_knock` and `gust_down`, +12 % a rank.
- `tempest` (group `tempest`): × `gust_reach`, +8 % a rank.

## Network, saves

- Protocol 40 → 41 (`request_gust`, `gust_hit`, the new flags). No save change: knocked-down and pushes are not saved.

## Not in this branch

NPC dragons do not gust. The gust does not blow out fires, bend grass or move loose things. (Since 2026-12-30 it blows a gap in forest fog: docs/design/forest_fog.md.) It gives the gusting flier no lift.

## Console and tests

- Console `gust` (gust now), `effect down [s]` (knock the player's body down), `down <id> [s]` for a creature (a rider is thrown).
- Unit: `test_gust_rules` (cone, reach, falloff, knock and down by size, pitch in the air), `test_status_effects` (down timer and flag), `test_human_motion` (push, no input while down), `test_dragon_state` (new flags), `test_upgrade_rules`, `test_hud_layout` (7 slots).
- Scenario `wing_gust`: a deer and a wolf in front knocked back and down (lying, not moving, up again later), one behind untouched, a big NPC dragon only pushed, a mounted knight thrown and its horse bolting, an NPC archer knocked down not shooting; cooldown and stamina; screenshots `gust_windup`, `gust_contact`, `gust_down`.
- mp test: BotA gusts BotB's human player: knocked down on BotB's machine (pushed, no attacks), FLAG3_DOWN seen by the server; the tail sweep pushes it.

## Tasks

1. Design note (this).
2. The gust: input, `DragonDef` fields, `GustRules`, server cone and pushes (animals, NPC humans, dragons), state flag, pose, `GustFx`, sound, HUD slot, console; scenario part.
3. Knocked down for creatures: `StatusEffects.knock_down`, brains and strikes paused, lying look; NPC riders thrown.
4. Human players: push and knock-down (`gust_hit`, `HumanMotion`, move-check slack, weapons refused, `FLAG3_DOWN`), mounted players thrown, tail sweep pushes humans; protocol 41.
5. Upgrades `storm_wings`, `tempest`, wiki, mp test, play-test checklist.
