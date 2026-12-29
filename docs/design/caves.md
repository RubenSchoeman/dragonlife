# Big caves and cave visuals (side branch `feature/big-caves`)

Owner request 2026-12-28: caves like Minecraft's, big enough for a grown dragon, with a look of their own. Owner's picks: **break old saves** (bump `TerrainShape.GENERATOR_VERSION`), and all four visuals (floor, wall and ceiling coloured apart with depth bands; dark caves with a glow carried by the dragon; a short dark cave fog; stalactites, stalagmites and glowing crystals).

## Size of things

An adult dragon stands about 2.5 m high and spans 13 m with its wings open; a hatchling is about a quarter of that. So:

| Kind | Size | Who uses it |
|---|---|---|
| Cheese caverns | 20–60 m rooms, flatter than tall, with rock pillars | flying inside, nesting |
| Spaghetti tunnels | 8–16 m wide, winding, long | an adult walks, climbs, glides |
| Noodle passages | 2–3 m wide | hatchlings and the young; an adult digs to widen them |

## Shape

Written twice as before (`TerrainShape.sdf_with_height` in GDScript and `TerrainGraphBuilder` as a voxel graph); the parity test `test_terrain_graph` compares them. All 3D noises are sampled with y squashed (`CAVE_Y_SQUASH`), so caves run more sideways than up.

- **Mask** (as before): caves only under land (surface above about +4 m) and down to about 200 m below the surface (`1 − smoothstep(160, 220, depth)`), so the sea floor has no holes and deep rock stays solid.
- **Cheese:** one 3D noise (period 170 m, 2 octaves); air where it is above `CHEESE_THRESHOLD`. Value × `CHEESE_SCALE` ≈ metres. **Surface guard:** pushed back below 12–30 m depth (`− (1 − smoothstep(12, 30, depth)) × 40`), so a cavern never opens the land from above.
- **Pillars:** a 2D noise (period 30 m); where it is above `PILLAR_THRESHOLD` the cheese is rock again from floor to ceiling. Only cheese gets pillars (a tunnel with a column in it would block a dragon).
- **Spaghetti:** two 3D noises (period 120 m, 2 octaves) both near zero make a tube (as the old tunnels); its radius wanders between 0.10 and 0.20 by a slow 2D noise, so a tunnel narrows and widens along its way.
- **Noodles:** two 3D noises (period 45 m, 1 octave), a thin tube (radius 0.07); only from 8 m down.
- **Entrances:** only spaghetti and noodles reach the surface, and only inside cave-mouth zones (the hills field, about 15 % of the land; as before). Elsewhere they stay at least a few metres down.
- `cave = max(spaghetti, noodles, cheese) − (1 − mask) × CAVE_OFF`, `sdf = max(y − h, cave)`.

Every term multiplies its radius (or threshold room) by the mask, so in masked rock the cave value stays far below zero: the voxel engine's range analysis then fills deep blocks without sampling the noises (the cost of deep rock stays low).

**Cost.** Before: three 3D noises of 2 octaves (6 octave evaluations a voxel under the land). After: cheese 2 + spaghetti 2 × 2 + noodles 2 × 1 = 8, plus two cheap 2D noises. Measured with `worldgen` (first collision time) and `perf_full`.

**Save break.** `GENERATOR_VERSION` 1 → 2: an old save is refused with the message that already exists ("Made with terrain generator 1; this game has 2") in the load menu. No migration (owner's pick: edits made on the old ground would land in the wrong places).

## Look

### Colours (terrain shader)

Underground faces (more than about 5 m under the surface height in the world map, `buried`) are coloured by which way they face, from the biome's cliff colour:

- **floor** (normal up): darker, browner, a little dust;
- **wall** (steep): the cliff colour, with **depth bands**: horizontal strata every few metres, lighter and darker by a hash of the band's index (and a wobble so the bands are not ruler-straight);
- **ceiling** (normal down): darker and cooler.

Bands go deeper with depth: past about 60 m below the surface the rock turns darker and redder.

### Darkness

Underground faces get no sky light and no sun: the terrain shader has its own light function (Lambert and a soft highlight) where the sun's light is multiplied by `1 − dark`, and the ambient light goes down to 4 % through `AO` (`AO_LIGHT_AFFECT` 0). `dark` runs 8–20 m under the map's surface height, deeper than the colour (5–10 m), as the map's 32 m height can read a few metres low on steep slopes. Other lights (the dragon's glow, fire, crystals) light them fully. So a cave is dark however it is lit outside, also seen from outside through its mouth.

`CaveRules.level` (plain) gives 0 outside .. 1 deep in a cave from the depth below the land's surface, the enclosure round the point (`AmbienceRules.cave`, as before) and **how much sky it can reach**: five rays (up and four tilted 0.5 rad) sphere-traced through the SDF to above the land's surface. Deeper than 8–22 m with no sky counts as a cave however big the room (a cavern's walls are past the enclosure's 14 m reach, so the old measure called it outside). `CaveSense` (a node of the world, this machine only) measures it at the camera 4 times a second and glides it (2.5 a second, eyes adjusting); the sky rig, the ambience (when its ear is at the camera) and the dragons' glow share it.

- **Glow (removed 2026-12-29, owner play-test of night vision; now the eyes glow, see `night_vision.md`):** every dragon carried a soft light over its back (`DragonGlow`, an OmniLight without shadows; `DragonDef.glow_color`, per species: fire warm orange, ice pale blue, water teal, earth amber; hybrids mix their parents'). Energy `CaveRules.glow`: 1.6 × the cave level, fading out 30–40 m from the camera, reach 16 m × size; hidden outside caves (no cost) and on eggs.
- **Fog:** the environment fog turns short and dark inside (density 0.03, colour near black-blue), blended by the level (before, far cave walls fogged to the bright horizon colour).
- The sky rig dims the ambient light to 30 % and the sun to 15 % with the level, so dragons and plants inside are dark too.

### Decor

`CaveDecorDef` (content `content/cave_decor/`, kind `cave_decor` in the registry): `stalactite` (ceilings, 0.8–5 m), `stalagmite` (floors, 0.6–3.5 m), `glow_crystal` (floors from 30 m down, rare, a cluster of pointed prisms that glows blue). Fields: place (floor or ceiling), look (spike or crystal), length range, thickness, lean, chance, depth range, clearance (the cave must be at least this tall over the spot), colour, glow colour and energy.

`CaveDecor` (plain, worker threads): a 32 m cell is crossed by 8 × 8 jittered columns scanned down through the GDScript SDF (1.5 m steps, edges halved 5 times) from 8 m to the caves' end; rock to air is a ceiling, air to rock a floor, with the clear height between (pockets under 1 m skipped). Each spot gets at most one piece, kinds tried rarest first, from the seed (the same on every machine; nothing networked or saved). About 14 ms a cell.

`CaveDecorLayer` (visuals only): while the camera is more than 2 m under the land's surface, cells within 96 m are placed (2 tasks at a time) and drawn as one MultiMesh per kind and cell (no shadows); dropped past 128 m. Pieces whose base was dug away are hidden (on each edit). The 8 nearest glowing pieces within 45 m get a light (9 m reach). Decor uses its own shader lit as cave walls are (no sun, 4 % sky light, other lights in full), so a stalactite never shows lit against a black ceiling.

Walls get no decor (the column scan finds only floors and ceilings), and decor does not collide (a dragon walks through a stalagmite). Revisit both if play-testing asks.

## Console and tests

- Console `cave [find | go [cavern|tunnel|noodle] | decor [on|off]]`: `find` names the nearest cave of each kind and the camera's cave measure, `go` puts the dragon in one, `decor` shows or hides the decor and counts it.
- Unit: `test_terrain_graph` (parity, more samples in caves), `test_terrain_shape` (caverns, tunnels and noodles exist at their sizes; the surface guard; none under the sea), `test_cave_sense`, `test_cave_decor`.
- Scenario `caves` (renderer): finds each kind near the start, checks it is hollow in the voxels, an adult fits a spaghetti tunnel and a cavern, screenshots inside each (dark, the glow, fog, decor), from outside into a mouth.

## Tasks

1. Design note (this).
2. Cave shapes + generator version 2 (`TerrainShape`, `TerrainGraphBuilder`, unit tests, `worldgen`, console `cave find|go`).
3. Cave colours and darkness (terrain shader).
4. `CaveSense`, the glow, the cave fog and ambient.
5. Cave decor (`CaveDecorDef`, `CaveDecor`, layer).
6. Scenario `caves`, wiki `world.md`, ask the owner for a full check (world generation changed).
