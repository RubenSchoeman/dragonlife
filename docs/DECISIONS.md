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

## Phase 0 spike results

_To be filled in Phase 0._

- (a) LOD terrain view distance / frame time:
- (b) Runtime dig + collision update:
- (c) Terrain collision on headless server:
- (d) Dig-op replication between two peers:

## Performance budgets

_To be set after spike (a)._
