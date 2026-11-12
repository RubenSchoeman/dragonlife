# Progress

## Resume prompt

Paste this after `/clear` to continue:

```
Continue DragonLife. Read docs/PROGRESS.md first. If I have given play-test feedback on Phase 1 (world generation), apply it first (design: docs/design/world.md). Then start Phase 2 (dragon controller): read Phase 2 in docs/ROADMAP.md and the "Findings to carry forward" lists in docs/DECISIONS.md, write docs/design/dragon.md first, then work through the Phase 2 tasks in order, testing (tools/check.sh) and committing each one. Tell me when to clear the context again.
```

## Current phase

**Phase 1 — World generation: all tasks done, waiting for the owner's play-test.** Next is Phase 2 (dragon controller), not started.

## Next task

1. Owner play-tests Phase 1 (checklist below) and gives feedback.
2. Apply feedback (tuning lives in `src/world/terrain_shape.gd` + `terrain_graph_builder.gd`, `content/biomes/`, `content/flora/`).
3. Start Phase 2: write `docs/design/dragon.md`, then the procedural dragon mesh.

## Phase 1 play-test checklist (owner)

Run `tools/run.sh` (another world: `tools/run.sh -- --seed=5`). Click to capture the mouse, Esc to release. WASD to move, Space up, C down, Shift fast.

- [ ] Fly over forest, plains, desert, swamp, coast, snow and volcanic land. Do they look different enough? Are biomes too small or too large (now roughly 1 km patches)?
- [ ] Mountains and valleys: good shapes? Too steep, too tall, too rare?
- [ ] Find a cave mouth and fly inside. Big enough? Too many or too few?
- [ ] Sea and lakes look acceptable?
- [ ] Trees, bushes, rocks: density and size right next to a future ~8 m dragon?
- [ ] Does the frame rate hold while flying fast (Shift)?

There is no on-screen console yet, so biomes cannot be jumped to in a normal run; screenshots of each are produced by `tools/screenshot.sh biomes` and `tools/screenshot.sh flora` in `out/`. Day and night: `tools/screenshot.sh daynight` (a full day takes 20 minutes in a normal run).

## Last session (2026-11-12, Phase 1)

- `docs/design/world.md` written.
- Terrain: `TerrainShape` (formulas) + `TerrainGraphBuilder` (voxel graph) with a parity test; mountains, valleys, tunnels and caverns; flat-shaded terrain shader with LOD seam handling.
- Water: sea and lakes at y = 0, water plane, `WorldMap` textures for shaders.
- Biomes: 7 data files in `content/biomes/`, `BiomeSet` classifier, per-biome colours.
- Flora: 12 data files in `content/flora/`, `FloraScatter` (deterministic), code-built meshes, `FloraLayer` (threaded, two distance tiers).
- Day/night: `WorldClock`, `SkyRig`.
- Debug commands: `where`, `tp`, `findbiome`, `time`, `timescale`.
- `tools/check.sh` (unit tests + all scenarios headless); `docs/ADDING_CONTENT.md` started.
- 30 unit tests and 7 scenarios pass. Fly-through: 1.3 ms average, 13 ms worst frame (numbers in `DECISIONS.md`).

## Known issues / open questions

- Worst frame during fast flight is 13 ms, over the 8 ms target set in Phase 0 (60 fps still holds). Left for the performance pass.
- Not looked at by a person yet: all visual tuning (mountain shape, biome size, colours, flora density, night darkness) was judged from screenshots only.
- Tiny dark specks are visible on the terrain in screenshots; cause not found (possibly gaps between mesh cells).
- Caves are lit by ambient light like the outdoors; they should be dark (needs a design choice in Phase 2 or later).
- Water: no underwater look, no flooding of holes dug below sea level, all water at sea level.
- Flora ignores digging (plants would float over a dug hole) — handle in Phase 4.
- Biome borders in the colour map are soft (32 m texels); thin beaches can look blurred.
- Debug console has no on-screen UI yet (registry only); add the overlay when the first HUD is built (Phase 2 or 5).
- `tools/run_mp_test.sh` does not exist yet (Phase 3); `spikes/run_netdig.sh` is the pattern to copy.
- `tools/screenshot.sh` opens a real window on the desktop for a while (no Xvfb installed); `flythrough` takes about 80 s.
- Dig key default (`E`) is an assumption; confirm with owner at Phase 4.
