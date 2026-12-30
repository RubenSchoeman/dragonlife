# Grass (side branch `feature/grass`)

Owner request 2026-12-26 (a side feature branch, not a phase): draw as much grass, as far out, as we can, in the forest biome only for now. It sways in the wind and bends away from dragons that pass close and fast, and from the downdraft of their wing beats. The look is low-res and pixelated, which keeps it cheap. Performance comes first.

## What it is

- **Visual only, client only.** Nothing is networked or saved. Every machine works the grass out from the seed (where it grows) and from the dragons it already draws (what pushes it). A headless server makes no grass.
- **Data-driven.** `BiomeDef` gets a "Grass" group: `grass_density` (0..1, the share of the full blade density; 0 = no grass), `grass_height` (m), `grass_color` (at the root) and `grass_tip_color`, and for patchy grass `grass_patch_size`, `grass_patch_cover`, `grass_between_density`, `grass_between_height`. `forest.tres` has an even cover (0.6 m); `plains.tres` long grass in patches (owner follow-up, 2026-12-26, below). Adding grass to another biome is a content edit.
- **Rules are plain classes** (unit-tested): `GrassRules` (falloff with distance, detail level per tile, the push of a dragon and the bend it gives a blade) and `WindField` (the wind for a seed at a time). The shader repeats their formulas; the tests check the GDScript copy, and a comment in each says to change both.

## How it is drawn

```
seed ─► TerrainShape + BiomeSet ─► GrassMap (worker threads: 64 m blocks of 2 m texels)
                                      │  height, density, blade height, root + tip colour
                                      ▼
                          three wrap-around textures (512 × 512 texels = 1024 m)
                                      │
camera ─► GrassLayer: 16 m tiles in 128 m sectors, one MultiMesh per sector and detail level
dragons ─► pushers (position, radius, strength, flap) ─┐
WindField ─► wind vector + time ───────────────────────┴─► grass.gdshader (vertex: place, thin out, bend)
```

### The grass map (`GrassMap`)

- A texel every **2 m**; a map of **512 × 512** texels covers 1024 m, addressed **wrap-around** (texel = world position mod 1024 m, the textures repeat). When the camera moves only the new 64 m blocks are worked out; nothing is moved.
- A block (32 × 32 texels, the same 64 m cell as the flora) is worked out on a worker thread: ground height (`TerrainShape.sample`), biome, slope (from the neighbouring texels), water, cave mouths, and the places plants never grow (castles, farm yards and fields, roads, ancient-tree feet; the same tests as `FloraScatter`). The biome's grass (density, height, colours) is blended bilinearly from the biomes at the WorldMap's 32 m grid points, the grid the terrain's ground colour comes from, so grass thins out exactly where the ground turns from green to sand (with exact 2 m biome edges it grew on sand-coloured ground). One sample costs ~4.5 µs, so a block takes ~5 ms of a worker and a full map ~1.2 s spread over the pool.
- Dug ground: on the main thread, texels whose ground has been dug away get no grass (as flora: `EditLog.is_dug`), again for the blocks an edit touches.
- Textures: data (RGBA float: height, density, blade height), root colour and tip colour (RGBA8). Blocks are copied in with `Image.blit_rect`; the textures are uploaded at most every few frames.

### Long grass in patches (plains)

Owner follow-up (2026-12-26): long grass in patches, with bare or short ground between. The owner asked for a savanna; there is no savanna biome and adding one would change world generation (saves refused), so the owner chose the plains.
- The patches are cut from a seeded noise (`GrassRules.patch_noise`: OpenSimplex, 3 octaves, sampled at position / `grass_patch_size`). `GrassRules.patch(n, cover)` turns a noise value into 0 (between) .. 1 (inside), with a soft edge; the cover maps onto the noise so the share covered is about `grass_patch_cover` (unit test). `GrassRules.patched` scales the density and height between the patches by `grass_between_density` / `grass_between_height`.
- Each of the four 32 m grid corners applies its own biome's patches before they are blended, so a forest beside a plain keeps its even cover.
- Plains: 1.3 m blades, straw tips, patches ~14 m across over 45 % of the ground, between them 30 % density at 30 % height (0.4 m). Same wind, same push and downdraft (the bend scales with blade height).

### Blades and detail levels (`GrassLayer`, `grass.gdshader`)

- A blade is **one triangle** (3 vertices): opaque, no texture, no alpha test, no shadow casting, both sides drawn. It turns its face to the camera round the vertical axis. The colour runs from root to tip in **three hard bands**, with a chunky world-space pixel tint (texels of 1/6 m), so it reads as low-res pixel grass, not smooth blades.
- Full density is **24 blades per m²** (× the biome's `grass_density`, per blade against a random number, so density can fade across a biome edge).
- **Constant blades on screen:** within `NEAR` (24 m) every blade is drawn; farther, a blade is kept when its rank is under `keep(d) = (NEAR / d)²` and drawn `1 / sqrt(keep)` times wider (up to 8×). The projected area of the ground falls with d², so the screen stays about as full and the number of blades grows only with log(distance): ~220 000 blades out to 400 m over all-forest ground. Blades about to be dropped shrink first, so nothing pops. In the last 15 % of the range blades sink into the ground.
- A **tile** (16 m) holds up to 6144 blades in a fixed R2 low-discrepancy order (the first n of them are an even spread). Six meshes hold the first 6144, 1536, 384, 96, 24 and 6; each tile is drawn with the smallest one that holds every blade its nearest point keeps. Tiles with no grass are not drawn at all, so a non-forest view costs nothing.
- Tiles are put into **sectors of 128 m**, one `MultiMeshInstance3D` per sector and level that has tiles (each with its own bounding box, so Godot culls them off screen). The tile list is redone when the camera moves 6 m, on a worker thread (`GrassLayer.list_tiles`), and drawn a few frames later; only sectors whose tiles changed are sent to the graphics card.
- Draw range: 400 m × the view-distance option, at most 416 m (the map's reach: 7 blocks less half a block).

### Wind (`WindField`)

There is no wind or weather system yet (only the ambient wind sound). `WindField` is a deterministic wind for the seed: the direction wanders slowly round a seed-picked prevailing one (a few minutes a swing), the strength rises and falls (0.15..0.65). In the shader, **gusts** travel across the grass along the wind (long waves, 40 and 17 m, moving at 6 and 7.8 m/s) and each blade flutters a little at its own phase. The time is local, so two machines may see different gusts; that is fine for a look.

### Bending away from dragons (`GrassRules.push`)

Each frame the layer makes a **pusher** for every dragon within 120 m of the camera whose body is near the ground (at most 16, nearest first): its velocity from its position frame to frame (so remote dragons work too), its height over the ground and its size.
- **Moving:** strength = `smoothstep(3, 14, speed)`, fading out from 0.6 to 1.5 body lengths above the ground; radius 1.3 body lengths. Blades bend outward from the dragon and a little along its path.
- **Standing or walking slowly** on the grass: a small flattening under the body (0.3).
- **Wing beats (downdraft):** while flapping, strength fades from 1 at the ground to 0 at 4 wingspans up, radius grows from 1 to 2.5 wingspans with height; the push is outward from the point under the dragon and pulses with the beat, as a ring that runs outward.
- Pushers ease in and out (the grass springs back over ~0.4 s).
- Bend of a blade = wind + the pushers' `dir × strength × (1 − d/r)²`, capped at 1.3 (a blade lies almost flat). The tip leans by the bend and drops so the blade keeps its length.

## Debug and tests

- Console `grass [on | off | stats | range <m>]` (stats: tiles, blades drawn, blocks ready, pushers); start option `--nograss` (e.g. `tools/screenshot.sh perf_full --nograss`) starts with it off, for measuring.
- Unit tests: `test_grass_rules` (falloff, levels, push strengths, bend, patch cover), `test_wind_field` (deterministic, bounded, smooth, seed-dependent), `test_grass_map` (forest and plains get grass, the other biomes none, water none, plains in tall patches with short grass between).
- Scenario `grass`: forest at seed 1's start has grass round the dragon, a desert or plains spot has none, a fast low pass and a flap make pushers, frame time with grass on and off (screenshots `grass_near`, `grass_far`, `grass_push`, `grass_flap`, `grass_plains`); the plains have long grass in patches and are measured on and off.

## Frame cost

Measured 2026-12-26 with the real renderer, vsync off, 1280 × 720, GTX 1080 Ti, 16 threads, seed 1.

| Measurement | Grass off | Grass on |
|---|---|---|
| `grass` scenario: an adult dragon on flat forest, the camera turning a full circle (6 s) | 1.39 ms avg, 2.62 ms p99 | 1.78 ms avg, 3.38 ms p99 (+0.39 ms; ~218 000 blades, 810 tiles in 43 draws) |
| `perf_full` nest stretch | 2.05 ms avg, 4.24 ms p99 | 2.06 ms avg, 3.91 ms p99 |
| `perf_full` flight stretch (30 s low over forest and lair) | 1.95 ms avg, 4.49 ms p99 | 2.11 ms avg, 4.71 ms p99 |
| After plains long grass (same day): `grass` scenario, forest | 1.29 ms avg, 2.33 ms p99 | 1.67 ms avg, 2.95 ms p99 (+0.38 ms; ~225 000 blades) |
| `grass` scenario, plains: free camera 2.5 m up in long grass, turning a full circle | 1.16 ms avg, 1.72 ms p99 | 1.44 ms avg, 2.08 ms p99 (+0.28 ms; ~209 000 blades, 1048 tiles in 51 draws) |

The CPU side (`PerfStats` part `grass`: the map's blocks, the tile lists and the pushers) is ~40 µs a frame on average (20 ms per second); its worst frame in flight was 2.6 ms, when the tile lists are redone (every 6 m) on a frame that also copies new blocks in. The terrain samples run on worker threads. Everything stays far inside the budgets (8 ms average, 16.6 ms p99).

How it was measured: `tools/screenshot.sh grass` (notes `frame_on`, `frame_off`, `grass_cost_ms`); `tools/screenshot.sh perf_full` and `tools/screenshot.sh perf_full --nograss`.

## Known limits

- The grass height is bilinear from 2 m samples of the generated surface; far away the terrain mesh is coarser and blades may float or sink a few cm (they are sunk 0.1 m).
- Right at the edge of a block still being worked out, the outermost metre may read the old block's height for a few frames.
- No grass on dug ground; burnt ground, frost and ice patches do not touch the grass yet.
- Seen from high above, blades are thinned by the 3D distance and seen end-on, so a forest from 30 m up reads mostly as ground colour with grass near the edges of view.
- Blades are shared between machines only through the seed; the push uses the dragons each machine draws (so other animals and humans do not push it).
