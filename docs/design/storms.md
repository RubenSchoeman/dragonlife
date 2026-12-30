# Storms (side branch `feature/storms`, 2026-12-27)

Owner request: storm events, a big mass of thick cloud crossing a large area
in one direction, with rain, lightning and thunder, and strong turbulent
wind that makes flying hard. Builds on `feature/clouds` (`clouds.md`): the
first weather that changes gameplay, so unlike the clouds it is decided on
the server, sent and saved.

The owner's words:

- "Make storm events with lightning and thunder by spawning a lot of clouds
  and making them cross a large area."
- "Storm events are difficult to fly because of strong winds pushing the
  flying creatures in a direction, so I want the dragons to experience
  turbulence."
- "Choose a random direction away from a player, then start spawning the
  clouds in thick layers that all travel in the same random direction, so
  that players can try to avoid them."
- "Lightning in the air passes through dragons, but on the ground it kills
  them if hit."

## The storm (`StormState`, plain, every machine)

At most one storm at a time. Its whole state is a few numbers:

| Field | Meaning |
|---|---|
| `def` | the `StormDef` (content) |
| `origin` | where its middle was (x, z) at `start` |
| `angle` | the direction it travels (rad, `Vector2.from_angle` in x, z) |
| `speed` | m per in-game second |
| `start`, `life` | clock seconds it began, and how long it lasts |
| `length`, `width` | its footprint (m), along and across the way it travels |
| `seed` | its clouds and bolts |

Its middle at clock `t` is `origin + dir × speed × (t − start)`. Everything
else (its clouds, how hard it rains and blows at a point, its wind at a
moment) is worked out from these and the shared clock, so every peer sees
the same storm with one small dictionary sent. The server decides it and
sends it with every time sync and at once when it starts or stops; it is
saved in world.json (world format 6).

**Strength** at a point, 0..1 (`StormState.strength_at`): the footprint is
a rounded box (an ellipse-ish superellipse, power 4) of `length` × `width`;
full inside, falling to nothing over `edge` (1.5 km) at its rim; times a
ramp in time (it builds over `grow_seconds`, dies over `fade_seconds` at the
end of its life). Rain, darkness, wind and lightning all follow it.

**Where it starts** (`StormState.make`, decision): the server picks a random
bearing round a player and puts the storm's middle `spawn_distance`
(10 km) away on it, so its front (5 km nearer) comes into view at the far
fade of the clouds (5.8 km) as a wall on the horizon. It travels toward that
player's spot, turned at random by up to `aim_spread` (±35°): it crosses
near the player most times, and there is time (about 5 minutes) to see it
coming and fly out of its way. Its life is enough to cross the start spot
and go as far again beyond (2 × spawn distance / speed, about 21 minutes of
in-game seconds at 16 m/s). The console starts one the same way
(`storm start`) or right on top of you (`storm here`, which grows in over
30 s).

**How often** (decision; ask the owner): on average one storm every two
in-game days (`StormDef.per_day` 0.5, the world ratio `storms`
multiplies it, 0 = no storms on their own), only while players are on, not
within one day of the last one. Checked by the server once an in-game hour,
the storm kind picked by weight.

## Clouds (`StormClouds`, plain; drawn by `CloudLayer`)

A storm's clouds are worked out from its seed in *storm space* (x along the
travel, z across, the middle at 0): a grid of `cell` (1.1 km) cells over the
footprint, each with

- a **shelf**: a deep, nearly black bank (`storm_shelf`, shape `bank`, base
  330–420 m, 1.4–2 km wide, 800–1050 m thick) in every cell whose middle is
  inside the footprint: the storm's thick base. In a cell with a tower it is
  centred on the tower and made at least 1.2 times as wide, so the tower's
  pale foot does not show through the dark base. Owner request 2026-12-30:
  "I think it will look better if the base of the storm is at least x4 times
  thicker" (it was a sheet 120–240 m thick, 186 m on average; now 940 m);
- a **tower**: a dark cumulonimbus (`storm_tower`, base 420–520 m, up to
  2.8 km tall, anvil) in a share of cells, most at the front third (the
  moving wall), fewer behind;
- ragged **scud** (`cumulus_fractus` look, darker) under the shelf along the
  front edge.

A 7 × 12 km storm has about 80 clouds: 50 shelves, 20 towers and 10 scud
(only those within the clouds' draw range get a mesh; three filled and two
built a frame). `CloudLayer`
hangs them under a second root node, `Storm`, moved to the storm's middle
and turned to its heading every frame (one transform, like the drift root),
built two a frame nearest first. As the storm builds up and dies away its
clouds fade in and out into the sky behind them (`presence`, an instance
uniform in `cloud.gdshader`: the far fade's sky colour, the last third
dithered away; their shadows and the in-cloud fog fade with them). Owner
play-test 2026-12-27: they first shrank, which looked as if they ran off
every way. The shelf and the scud
get a quarter of the clouds' distance haze (`CloudDef.haze` 0.25), or the base
turns sky blue from afar; the towers get all of it. They fade with distance like every cloud (3.8 to 5.8 km), so the storm
comes into view as a dark wall, not with a pop: its front clouds (2.2 km
ahead of its middle) appear when the middle is about 7 km away, some three
minutes before the rain reaches you. Shadows: copies of their specs at
their drift-space spot go into the cloud shadow map, repainted every 2 s
while a storm is in range (the storm and the drift move apart). Inside one,
the white-out fog (dark grey here, as the storm darkens the sky).

## Rain, darkness, sound (`WeatherLayer`, `SkyRig`, `Ambience`)

The storm's look is on its `StormDef` (rain 1, sun 0.12, grey 0.92, fog
2.4). `WeatherLayer` blends the weather towards it by the storm's strength
at the camera (rain and greyness take the larger, overcast stays the
weather's), less above 1.5 km (over the shelf, among the towers). The rain
slants the way the storm blows (a steady 6 m/s: the rain shader moves each
drop by wind × time, so the gusts themselves would scatter the drops). Deep
in the storm the sky's colour and the ambient light fall to half
(`SkyRig.storm_dark`), and inside a cloud the white-out turns grey. The ambience's rain and wind loops follow; the
`wind_howl` loop rises and whistles higher with the storm wind at the ear (polish.md, "Ambience").

## Wind and turbulence (`StormWind`, plain, unit-tested)

The wind at a point and moment is a pure function of the storm state, the
point and the clock (FastNoiseLite from the storm's seed, the same on every
machine):

    wind = strength × (dir × push + gust_noise(xyz, t) × gust + up_noise × updraft)

`push` 11 m/s along the travel, `gust` 9 m/s sideways turbulence, `updraft`
6 m/s up and down bumps; the noise changes over ~250 m and ~1.5 s, so the
dragon is shoved about and bounced. It acts on every **flying** dragon
(players and NPC dragons; `Dragon` adds it to its velocity in the air, like
a knock-back, and takes it out again after moving), not on the ground or in
the water. The camera shakes a little with the gusts. Tunable by
`StormDef` numbers and the world setting `storm_wind` (ratio, 1 =
normal; 0 = no push).

**Client prediction:** the player's client works out the same wind from
the same state and clock (synced every 10 s; a fraction of a second of clock
difference moves a gust by a few cm). The server's move check
(`MoveCheck`) allows `StormWind.max_speed` (push + gust + updraft: the gust is clamped to its size, so the wind never blows harder) on
top of the dragon's own top speed while the player is in a storm, and the
updraft on top of the climb a dragon out of stamina may show.

## Lightning (`StormService` on the server, `LightningView` on clients)

- The server strikes `strikes_per_minute` (24) times a minute anywhere in
  the storm where strength > 0.5 (random times, from its own random number
  generator, not the seed). `target_share` (35 %) of strikes go for
  something standing in the storm (a player, an NPC dragon, an animal, a
  human), landing within 0–12 m of it; the rest at a random spot. They come
  down at the ground height there (the sea's surface on water).
- **What a bolt does** (owner): anything **on the ground** within
  `hit_radius` (5 m plus its body radius) of the strike point is killed:
  dragons standing, walking, swimming or clinging (motion mode not AIR),
  human players, NPC humans, animals (decision: lightning does not tell
  dragons from the rest; ask the owner). A dragon **in the air** is not hurt:
  the bolt passes through it. Eggs too (they lie on the ground). Damage goes
  through the usual damage path, so creative mode spares you.
- A bolt lights the struck tree or ground `fire_chance` (15 %) of the time
  (FireService.strike, as the lightning hybrid's bolt does).
- The server sends each strike (point, bolt seed) to every client within
  `hear_range` (14 km); a host draws its own.
- **Clients** draw the bolt at once: a jagged, branching ribbon from the
  cloud base (450 m) to the point (`LightningBolt.points`, from the bolt
  seed; camera-facing quads, unshaded opaque white, wider with distance),
  flickering for 0.35 s (always drawn its first two frames, so a slow frame
  cannot hide it), and a flash of the sky and ambient light (`SkyRig.flash`,
  stronger the nearer). No real light at the point: the first one hitched
  the frame by 86 ms while its shaders compiled. **Thunder** comes after
  distance / 343 s: a sharp crack within 1.2 km, a long rolling rumble
  farther, quieter with distance, none beyond the hear range. Sounds are
  recipes (`thunder_crack`, `thunder_rumble`).

## Content (`StormDef`, `content/storms/*.tres`)

One kind to start, `thunderstorm`: weight, per_day, length, width, edge,
speed, spawn_distance, aim_spread, grow/fade seconds, cell size, tower share
(front, back), the cloud kinds (shelf, tower, scud), the look (rain, sun,
grey, fog), wind (push, gust, updraft, gust scale and rate), lightning
(strikes per minute, target share, hit radius, fire chance). Cloud kinds
`storm_shelf`, `storm_tower`, `storm_scud` in `content/clouds/` with weight
0: the normal sky never picks them (the registry allows weight 0 for kinds a
storm names).

## Console

`storm [start [kind] | here [kind] | stop | strike [here] | wind | list]`:
show the storm (kind, middle, heading, distance and bearing from you,
strength and wind where you are, time left, strikes so far); start one
(server, round you; `here` on top of you); stop it; strike (`here`: on
you, else at random in the storm); the wind where you are.

## Tests

- Unit: `test_storms` — `StormState` (middle moves with the clock, strength
  inside, at the rim, outside, ramp, start far from the player heading near
  it, dict round trip), `StormClouds` (deterministic, in the footprint,
  towers at the front), `StormWind` (deterministic, zero outside, within
  `max_speed`, pushes along the travel on average), `MoveCheck` with wind,
  `StormRules` (strike targets, who is killed: ground yes, air no), save
  migration 5 → 6.
- Scenario `storm` — starts a storm on the player; rain and darkness inside;
  a flying dragon drifts downwind; a strike on the dragon on the ground kills
  it, in the air does not; `storm stop`; save and load keep the storm; with
  a renderer, screenshots of the wall from afar, inside, and a bolt, and the
  frame cost.
- Scenario `storm_base` (test level) — the base is at least 4 times its old
  thickness, cloud nearly everywhere half way up, clear air under it; with a
  renderer, screenshots from in front, near, the side and under it.
- Multiplayer: the server starts a storm; both bots are told the same storm;
  a strike reaches them.

## Measured (2026-12-27, GTX 1080 Ti, 1280 × 720, scenario `storm`)

- Frame: 1.8 ms without the storm, 2.1 ms with it drawn round the camera
  (0.14–0.47 ms over a few runs: run-to-run noise is about as large).
- A strike: about 1 ms (bolt mesh of some 300 faces).
- Hovering 3 s in the storm: blown 27–33 m downwind; gusts 3–20 m/s.
- With the thick base (2026-12-30): 76 storm clouds, 281,000 faces all drawn
  (168,000 before); the storm costs 0.1 ms a frame in the scenario `storm`.
