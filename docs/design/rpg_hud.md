# RPG HUD (side branch `feature/rpg-hud`, 2026-12-27)

Owner request (2026-12-27): show the ability as a circle that drains to show
how much is left, with the dragon's own element icon (drawn in code) and its
key from the InputMap. Owner's picks for the rest:

- an **action bar** at the bottom centre: bite, claw, the ability in the
  middle, dig, roar/display, each with its key and a cooldown sweep;
- a **status effects row**: burning, frozen, wet, slowed, carrying,
  exhausted, with timers;
- the vitals reworked into this RPG layout.

The HUD stays a reader (it changes no state) and stays one `CanvasLayer`
drawing on one `Control` with `draw_*` calls: no textures, no theme, no
extra nodes per frame. Everything it draws is flat shapes and the fallback
font, like the rest of the game's art (CLAUDE.md rule 8).

## Layout (dragon)

All of it sits at the bottom centre, one block, scaled with the screen
height (1080 px = 1.0, clamped 0.75–1.5; `HudLayout.scale_for`):

```
                 [🔥 3s] [❄ 4s] [💧 22s] [🐾 40%] [😮‍💨]        status row
       ┌──────────────── Health ─────────────────┐ 
       └──────────────── Stamina ────────────────┘
  ▮    [ Bite ][ Claw ] ( ABILITY ) [ Dig ][ Display ]    ▮
 food     M1      M2         Q         E      R hold      water
       ════════════════ XP ════════════════ (7)
```

| Piece | What it shows |
|---|---|
| Health | A wide red bar over the action bar (the most important number). Turns darker red below 25 %. |
| Stamina | A thinner yellow bar under health. Blinks orange "Exhausted" while exhausted (as before). |
| Food, water | Two upright gauges at the two ends of the action bar, each with its icon (meat, drop) under it. Blink below 15 %. |
| Action bar | Four square slots and the round ability slot in the middle (below). |
| XP | A thin green bar under the action bar, the level in a small badge at its right end ("max" when at the top). |
| Status row | Small round chips over the health bar, one per active status, left to right in a fixed order (below). |
| Creative | A small "Creative" tag left of the health bar. |

Gone from the bottom left: the old five labelled bars, the XP line and the
hunt sense line (the hunt sense is now a status chip, below).

A **human player** gets the same block without the action bar and the
ability: health, stamina, the food and water gauges at the ends of an empty
row, XP, the status row, and the weapon/horse line in the action bar's place.
An **egg** keeps its "Hatching in m:ss" text. Death, target line, nesting
text, "Saved", the FPS counter and the home marker do not move.

## The ability circle

The middle slot is a circle (radius 34 px at scale 1, bigger than the 46 px
square slots so it reads as the main one):

- **Ring**: the `energy` vital as a ring around the edge, drained
  clockwise from the top as energy is spent; the empty part is dark. Colour:
  the ability's own `color`.
- **Icon**: the ability's element, drawn in code (`HudIcons`), in the
  ability's colour. Which icon is data: `AbilityDef.icon` (one of
  `HudIcons.ELEMENTS`: `flame`, `snowflake`, `drop`, `rock`, `bolt`,
  `crystal`, `steam`, `magma`, `hail`, `mud`; empty = a plain orb). The
  registry rejects an unknown icon name. New abilities pick one of the
  existing icons; a new icon shape is new drawing code.
- **Key**: the `ability` action's key from the InputMap (`InputDefaults.key_name`,
  shortened by `HudKeys.short`: "Mouse 1" → "M1"), under the circle.
- **Cooldown**: a projectile's time between shots is a dark sweep over the
  icon (like the square slots). A breath has none.
- **Empty or locked out**: the icon dims while the bar cannot pay for a use
  (a projectile's `energy_per_use`, or the breath's "let go first" lockout,
  `Dragon._breath_spent`). Breathing: the circle glows.
- No ability (a species without one): the slot is drawn empty and dim.

## The action bar

| Slot | Action (key shown) | Icon | Cooldown sweep | Lit while |
|---|---|---|---|---|
| Bite | `bite` | jaws | `DragonDef.bite_cooldown` from the press | gripping/carrying |
| Claw | `claw` | three slashes | `DragonDef.claw_cooldown` from the press | — |
| Ability | `ability` | element (above) | projectile `cooldown` | breathing |
| Dig | `dig` | pick | none (digging repeats while held) | digging; dim with nothing in reach |
| Display | `target`, "R hold" | sound waves | the display and its rest (`Dragon.DISPLAY_ANIM` + `DISPLAY_REST`) | displaying |

There is no separate roar in the game: the courtship display (the mating
call, from the radial menu on R held at a dragon) is the dragon's roar, so
the fifth slot is that, with "hold" under its key. It is a hint more than a
button: pressing R there still targets, as before.

Cooldown sweeps are **predicted on the owner's machine**
(`ActionCooldowns`, plain): a press starts a slot's sweep only when that
slot is not still cooling, the same rule the server's ready ticks use, with
the same durations from the defs. Nothing is sent for them: the vitals copy
arrives 10 times a second, too slowly for a 0.4 s sweep. A press the server
refuses (no stamina, too far) still sweeps; that is honest enough, the slot
would have been on cooldown anyway.

The sweep is a dark pie over the slot, shrinking clockwise from the top
(`HudShapes.pie`), with the seconds left as text when over 1 s.

## The status row

Order and sources, all read on the owner's machine:

| Status | When | Timer | Where it is known |
|---|---|---|---|
| Burning | `StatusEffects.burn_left > 0` | seconds left | server (`NetPlayer.effects`) → owner by `status_seen` |
| Frozen | slowed by something cold (frost breath, hail, frost ground) | seconds left of the ability slow; none while standing in frost | owner (`Dragon.effects`, `Dragon.patch_cold`) |
| Wet | wet (below) | seconds until dry | server → owner by `status_seen` |
| Slowed | slowed by anything else (mud, crystal) | as frozen | owner |
| Carrying | something in the mouth or claws | none; the load as "40 %" | owner (`DragonMotion.load`, the carried item/creature) |
| Exhausted | `Vitals.exhausted` | a ring filling up to the recovery mark | owner (vitals copy) |
| Hunting | the hunt sense on; dimmed while it charges back | seconds left | owner (`HuntService.local_left`) |

Hunting is not in the owner's list; it replaces the old hunt line under
the XP bar so that line's information has a home in the new layout.

A chip is a dark disc with the status's icon in its colour and a ring
showing the time left out of the time it had when it began or was last
topped up (`StatusRow` keeps that peak). Under it, the seconds left
("4s") or the load ("40%"). Chips appear and go without animation.

## What "frozen" and "wet" mean (new rules)

The list needs two states the game did not keep for a player's dragon:

**Frozen** is a slow from something cold. `AbilityDef.chills` and
`PatchDef.chills` mark the cold ones (frost breath, hail breath, the frost
patch). `StatusEffects.slow_cold` is set when a chilling hit gives (or
refreshes) the slow and cleared when the slow ends; `Dragon.patch_cold` is
true while the slow it stands in comes from a chilling patch. Frozen moves
exactly as slowed does; only the name and icon differ. NPC dragons and
animals keep the flag too (no use yet).

**Wet** (players' bodies, server; `WetRules`, plain):

| Rule | Value |
|---|---|
| Gets wet | swimming; standing in a patch that `douses` (the water jet's wet ground); under rain of at least 0.3 (weather or storm, not under an overhang); hit by an ability whose `plant_effect` is `water` (water jet, steam, mud spit) |
| Stays wet | 30 s after the last of those (`WET_SECONDS`) |
| Getting wet | puts out burning at once |
| While wet | a new burn lasts half as long (`WET_BURN` 0.5) |
| Lava | standing in a patch that `burns` dries it at once |

Wet is checked every 10 ticks per player (the rain query is the costly
part), counted down every tick. It lives on `StatusEffects` (`wet_left`)
beside the burning it fights, on `NetPlayer.effects`; NPC dragons and
animals do not get wet yet.

## Medieval style (owner request 2026-12-27)

Owner: "give the hud a medieval style. The hud should show what to press when hovering over a target to target the entity you are looking at."

- **Look** (`HudStyle`, drawing helpers only; the layout is unchanged): the block sits on an oak board in an iron frame with a brass inner line and brass rivets at the corners. Bars are iron cases with brass rims and pointed brass end caps, the fill with a light band on top and notches every tenth. Slots are bevelled dark oak in brass frames (a gold glow when lit); the ability circle, level badge and status chips are brass-rimmed medallions (the ability's with rivets round it). Key names are on small parchment plaques in dark ink. Text is a serif system face (`SystemFont`: Cinzel, Garamond, Georgia, … DejaVu Serif, Liberation Serif, Times New Roman, then Godot's own), parchment white.
- **Target hint:** under the aim dot, a parchment scroll with the R key on a plaque: "Target Deer" when R would target what the aim dot is near (`Targeting.preview_kind/preview_id`, the candidate the ring marks), "Next: Wolf" when a target is held and a tap would go on to another; nothing when the dot is on nothing or on the target held. The target held shows under it ("Deer, 23 m") on a small oak strip. `Hud.target_hint` (tested in the `target` scenario); names come from `Targeting.name_of`.

## Networking

One new owner-only RPC: `Session.status_seen(bytes)`, sent with the vitals
copy (every 6 ticks) while burning or wet, and once more when both end.
`PlayerStatusPack` (plain): burn seconds left and wet seconds left in
quarter seconds (u8 each, capped at 63.75 s), 2 bytes. Singleplayer and the
host read `NetPlayer.effects` directly. Everything else the HUD shows is
already on the owner's machine.

## Classes

| Class | Kind | Job |
|---|---|---|
| `HudLayout` | plain | rects of every piece for a screen size (tested: inside the screen, no overlaps, centred) |
| `ActionCooldowns` | plain | per-slot predicted cooldowns (press, step, fraction, left) |
| `StatusRow` | plain | the active statuses in order, with their timers and peaks |
| `PlayerStatusPack` | plain | the 2-byte burn/wet copy |
| `WetRules` | plain | when a body gets wet, the rain test |
| `HudIcons` | drawing | element, status and action icons as `draw_*` calls on a `CanvasItem` |
| `HudKeys` | plain | short key names for slots |
| `Hud` | node | reads state, asks the classes above, draws |

## Testing

- Unit: `test_hud_layout`, `test_action_cooldowns`, `test_status_row`,
  `test_wet_rules` (with `StatusEffects` wet/cold), `test_player_status_pack`,
  `test_hud_keys`; `test_content` covers the icon names.
- Scenario `rpg_hud`: a fire dragon breathes (ring drains), bites and claws
  (sweeps start), swims (wet), is set burning and gets wet (burning goes
  out), stands in frost (frozen), carries a corpse (carrying); checks the
  HUD's state each step and takes screenshots with the renderer.
- `mp` for `status_seen`.
