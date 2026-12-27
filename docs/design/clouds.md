# Clouds (side branch `feature/clouds`, 2026-12-27)

Owner request: clouds that fit the look, several kinds, the cumulus impressive
in size, and the big thick ones casting shadows if it is cheap.

## Look

Flat-shaded low-poly like the rest of the world: every cloud is a cluster of
lumpy low-poly balls ("blobs"), flattened at the base, lit by the sun with a
soft wrap so the shaded side stays a light grey rather than going rock-dark.
Vertex colour: white tops, a blue-grey base (each kind has its own two
colours). Opaque (no transparent pass, no sorting); near the camera they
dither away so a dragon can fly into one, and inside one the fog thickens to
a white-out.

## Kinds (data: `content/clouds/*.tres`, `CloudDef`)

| Kind | Base (m) | Width (m) | Tall (m) | Shadow |
|---|---|---|---|---|
| Cumulus | 520–650 | 700–1500 | 380–800, one to three domes | yes, dark |
| Cumulus humilis | 560–680 | 260–560 | 90–200, small fair-weather heaps | yes, light |
| Cumulus congestus | 500–620 | 800–1300 | 900–1500, towers | yes, dark |
| Cumulus fractus | 380–480 | 300–700 | 40–110, ragged scraps (mostly in rain) | yes, light |
| Cumulonimbus (rare) | 480–560 | 1400–2200 | 1800–2600, flat anvil on top | yes, darkest |
| Stratocumulus | 420–520 | 900–1800 | 70–140, flat lumpy sheet | yes, light |
| Altocumulus | 1500–1900 | 500–1100 | 40–90, a field of small puffs | no |
| Cirrus | 2600–3200 | 1200–2600 | 20–40, long thin streaks along the wind | no |

Mountains reach about 450 m, so cloud bases sit above them; a dragon can fly
up into every kind.

## Where clouds are (`CloudField`, plain, unit-tested)

- Deterministic from the seed: the sky is a grid of 1600 m cells in *drift
  space*; each cell holds at most one cloud, its kind picked by the kinds'
  weights against a "clear" weight. A slow noise over the cells (several km
  across) changes the cover, so some regions are clear and some overcast.
- The whole field drifts with the prevailing wind (`WindField.prevailing()`),
  `DRIFT_SPEED` (15) m/s of in-game time (owner play-test 2026-12-27: 4 m/s
  could not be seen moving) (`WorldClock.seconds`). The clock is
  shared, so every peer sees the same clouds in the same place. Nothing is
  networked or saved.
- `CloudShape` turns a cloud into blobs (local centre + radii) from the
  cloud's own seed; the mesh and the shadow both come from these blobs.
- Heaps vary (owner play-test 2026-12-27: "most clouds look the same"): each
  takes a form from its kind's `forms` (dome, twin towers, a ridge of domes,
  lopsided over a low shelf, flat-topped with turrets, a cluster grown
  together) and draws its own outline wobble, dome sharpness, blob size
  (chunky or fine, with the blob count to match), squash, lumpiness and base
  shade. Every crown gets a full column under it, so no top floats free.
  Scenario `cloud_gallery` shows eight of each cumulus kind side by side.

## Drawing (`CloudLayer`, client only)

- Clouds are known within `RANGE` (8.8 km) of the camera (shadows, inside
  tests) and get a mesh when a blob comes within `DRAW_RANGE` (6.2 km); built
  one a frame, nearest first, freed beyond. Worked out again every 400 m the
  camera moves in drift space.
- No pop-in (owner play-test 2026-12-27): from 3.8 to 5.8 km a cloud fades
  wholly into the sky colour behind it (the shader copies the
  ProceduralSkyMaterial gradient; below the horizon the horizon colour), so
  it is invisible before the camera's far plane (6 km) and when it is built.
  The `clouds` scenario flies 6 km and checks no cloud is built nearer than
  the end of the fade. All live clouds hang under one node moved by the drift, so a
  frame costs one transform. No shadow casting into the shadow map (cloud
  shadows have their own path below).
- Their own haze (36 % of the world's fog density) runs towards the same
  sky colour.
- `clouds [on|off|stats|cover <x>|near [kind]|spawn [n] [kind] [radius]|clear|bench [s]]`
  console command. `spawn` adds clouds at random round the player (drifting,
  shadowed, two built a frame), `clear` removes them, `bench` measures the
  frame with clouds on and then off and posts the result to the console.
  Scenario `cloud_bench` (real renderer, GTX 1080 Ti, 1280 × 720, noon, fair):
  the normal sky (46 clouds, 140 k faces) costs 0.33 ms; +50 cumulus 0.31 ms,
  +100 0.55 ms, +200 0.83 ms, +400 (1.2 M faces) 1.00 ms; the frame never
  went over 3 ms on average or 6.2 ms at the 99th percentile.

## Shadows

The real shadow map reaches 350 m, too short for clouds 600 m up whose
shadows should be seen across the land from the air. Instead:

- `CloudShadowMap` (plain) paints the shadow-casting clouds' blobs, seen from
  above, into a 512² image covering 8 km of drift space round the camera
  (16 m a texel; owner play-test 2026-12-27 found 256² too faint and soft;
  painted in about 60 ms on a worker thread):
  R = opacity, G = the blobs' height. Painted on a worker thread only when
  the camera has moved 1.5 km in drift space or clouds came or went;
  uploaded once.
- Global shader uniforms `cloud_shadow_map`, `cloud_shadow_rect` (corner +
  drift, 1/size) and `cloud_shadow_sun` (direction to the sun, strength).
  `cloud_shadow.gdshaderinc` projects a point up along the sun to the cloud
  height (twice: once at a guessed height, once at the height read there),
  samples the opacity, and darkens the albedo of faces that face the sun.
- Used by terrain, grass, water and flora (flora moved from
  StandardMaterial3D to `flora.gdshader`, the same look). Dragons, castles
  and farms are not darkened (small next to a cloud shadow; later if wanted).
- Strength fades out with a low sun and at night; off with the shadows
  option.

## Cost

About 30 clouds in view, 1–4 k triangles each, one draw call each. Shadow
lookup: two texture taps per pixel on the ground. Measured in the `clouds`
scenario (frame time with clouds on and off).

## Weather (added 2026-12-27, owner request)

Kinds as data: `content/weather/*.tres` (`WeatherDef`): clear, fair, cloudy,
overcast, rain. Each sets a cloud cover multiplier, multipliers on the cloud
kinds' weights (rain: no cumulus, fractus and stratocumulus), the overcast
deck (0..1), rain (0..1), the sun's light, how grey the sky turns and the fog.

- `WeatherState` (plain, unit-tested; every machine): spells of 8 in-game
  hours, each picked by weight from the seed, blending into the next over
  one hour. Fair is the most common, rain the rarest. Nothing networked.
- The console sets an override: `weather <kind> [hours] [now]` (blends in
  over half an hour, or at once with `now`; until `weather auto` without
  hours), `weather auto` blends back to the spells over an hour. The server
  sends the override with every time sync and at once when it changes, and
  saves it (world format 5).
- `WeatherMix` is the blended numbers at a moment.

Drawing (`WeatherLayer`, client only):

- Clouds follow the weather (`CloudField.weather`): every second the layer
  looks; when cover or a kind's weight moved, every known cell is looked at
  again. A cloud that goes or changes kind where it can be seen shrinks away
  over 25 s and the new one grows in; out of sight they just swap.
- The overcast deck: one grid (64 × 200 m cells) of two lumpy layers (the
  underside hangs down, the top bulges up) round the camera at 700 m, shaped
  in its shader by noise in drift space so it moves with the clouds; holes
  open as overcast falls below 1. Faded and hazed like the clouds. Above it
  the sun shines (no dimming, no grey, no rain); inside it, the white-out.
- Under the deck: the sky turns grey, the sun dims (overcast 0.25, rain
  0.18), ambient light rises a little and sun shadows soften
  (`shadow_opacity`), the fog thickens, cloud shadows fade out.
- Rain: 6000 thin streaks, one quad each turned to the camera, in a 50 m box
  wrapped round the camera in world space (moving does not drag them); a
  streak is dropped when its random number is over the rain level or it is
  under the ground (world map height). None above the deck or underground.
  Cost 0.02 ms a frame (scenario `weather`).
- Wet ground: the terrain darkens and shines a little (`weather_wet` global);
  wet in 20 s, dry over 150 s.
- Sound: a `rain` noise loop in the ambience, muffled in caves.

Not yet: rain putting out wildfires, puddles, snow in cold biomes, thunder.
