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
| Cumulus | 520–650 | 700–1500 | 380–800 | yes, dark |
| Cumulonimbus (rare) | 480–560 | 1400–2200 | 1800–2600, flat anvil on top | yes, darkest |
| Stratocumulus | 420–520 | 900–1800 | 70–140, flat lumpy sheet | yes, light |
| Altocumulus | 1500–1900 | 500–1100 | 40–90, a field of small puffs | no |
| Cirrus | 2600–3200 | 1200–2600 | 20–40, long thin streaks along the wind | no |

Mountains reach about 450 m, so cloud bases sit above them; a dragon can fly
up into every kind.

## Where clouds are (`CloudField`, plain, unit-tested)

- Deterministic from the seed: the sky is a grid of 1000 m cells in *drift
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
- `clouds [on|off|stats|cover <x>]` console command.

## Shadows

The real shadow map reaches 350 m, too short for clouds 600 m up whose
shadows should be seen across the land from the air. Instead:

- `CloudShadowMap` (plain) paints the shadow-casting clouds' blobs, seen from
  above, into a 256² image covering 8 km of drift space round the camera:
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
