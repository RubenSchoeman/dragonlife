# Decision log

Newest at the bottom. Each entry: date, decision, reason.

## 2026-11-12 — Initial interview

| Topic | Decision | Reason |
|---|---|---|
| Engine | Godot 4, latest stable (exact version pinned below once installed) | Native Linux, text-based scenes/scripts, headless test runs, built-in multiplayer |
| Language | GDScript for gameplay; native `godot_voxel` add-on for terrain | Fast iteration; heavy work stays native |
| Terrain | Smooth voxel terrain with LOD, fully destructible | Natural-looking dug tunnels; long view distance for flying |
| Visual style | Flat-shaded low-poly, simple palettes | Cheap to render, cheap to generate in code |
| World | Infinite, seed-based, chunk-streamed; only edited chunks saved | Suits fast flying travel |
| Multiplayer | Server-authoritative; singleplayer = local server; host-from-menu and headless dedicated from one build | One code path |
| Transport | ENet, join by IP (no Steam yet) | Simplest; revisit later |
| PvP | Always on | Owner's choice |
| Art | Models and animation generated in code; replaceable later | Reproducible, no art pipeline needed |
| Dragon types at launch | Fire, Water, Ice, Earth | |
| Death | Continue as a living offspring (bloodline); otherwise new egg in same world | Makes raising young matter |
| Growth pace | ~20 min in-game day, adult after ~8 days (2–3 h real time); tunable | |
| Courtship | NPC dragons and other players | |
| Dig control | Held key, default `E`, rebindable, aimed at camera target | Assumption — not yet confirmed by owner |
| Tracking | Docs in repo + git, one commit per completed task | |

## Pinned versions

Installed by `tools/setup.sh` (Godot and voxel add-on are git-ignored; GUT is committed).

- Godot: 4.7.2-stable, official build, at `.tools/godot/godot` (override with `GODOT=` env var)
- godot_voxel: Voxel Tools 1.7 GDExtension (release tag `v1.7x`), at `addons/zylann.voxel` — stock engine + extension chosen over the custom engine build so official export templates keep working
- GUT: 9.7.1, at `addons/gut`
- Renderer: Forward+ (Vulkan) for now; revisit Mobile renderer in the performance pass

## Phase 0 spike results (2026-11-12)

Measured on GTX 1080 Ti, 16 threads. Scripts: `spikes/terrain.gd`, `spikes/netdig.gd` (+ `spikes/run_netdig.sh`).
Setup: `VoxelLodTerrain`, Transvoxel mesher, 7 LODs, view distance 2048 m, mesh block size 32, untextured material.

- (a) LOD terrain: **pass.** 0.6 ms/frame standing still (max 1.2 ms), 0.6 ms average / 4 ms worst while flying at 40 m/s. First collision under the viewer after ~0.4 s. ~670 mesh blocks loaded. Bare terrain only — no flora, water, shadows tuning or entities yet.
- (b) Runtime dig: **pass.** `VoxelTool.do_sphere` in remove mode; collision followed within 17 ms (≈1–2 physics frames); 5 m sphere gave a 5 m deep hole.
- (c) Headless server: **pass.** Terrain generates, collides and can be dug with `--headless` (collision update 32 ms).
- (d) Dig-op replication: **pass.** Server and client generated identical voxel values from the seed, and matched exactly after applying the same op. One op is ~32 bytes.

**Decision gate: keep `VoxelLodTerrain` + deterministic generation + replicated edit ops.** No fallback needed.

Findings to carry forward:

- Edits only succeed in loaded areas ("Area not editable" otherwise). The server must keep a `VoxelViewer` (with `requires_collisions`) at every player, and should also keep one wherever AI needs to dig or collide. Wait for `is_area_editable` before applying queued ops, e.g. for late joiners.
- `VoxelGeneratorNoise` is plain 3D noise (floating blobs). Phase 1 needs a real generator: `VoxelGeneratorGraph` (native, fast, preferred) or `VoxelGeneratorScript` (GDScript, slow).
- The default material shows LOD seams and no flat shading; Phase 1 needs a terrain shader (flat normals from derivatives, biome colour, Transvoxel transition support).
- Edit persistence candidates in the add-on: `VoxelStreamSQLite`, `VoxelStreamRegionFiles` (evaluate in Phase 4 against storing an op log).
- The scenario harness accepts `spikes/<name>` as a scenario name.

## Performance budgets

Target 60 fps (16.6 ms) on the reference machine with the full game running. Terrain alone must stay under 3 ms average and 8 ms worst frame during the Phase 1 fly-through scenario at 2048 m view distance. Revisit when flora and entities exist.
