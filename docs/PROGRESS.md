# Progress

## Resume prompt

Paste this after `/clear` to continue:

```
Continue DragonLife. Read docs/PROGRESS.md, then the current phase in docs/ROADMAP.md and the "Findings to carry forward" in docs/DECISIONS.md. Start Phase 1 (world generation): write docs/design/world.md first, then work through the Phase 1 tasks in order, testing and committing each one. Tell me when to clear the context again.
```

## Current phase

**Phase 1 — World generation** (not started). Phase 0 is complete.

## Next task

Write `docs/design/world.md`, then build the real terrain generator (`VoxelGeneratorGraph` preferred) with mountains, valleys and caves from a seed. Read the "Findings to carry forward" list in `DECISIONS.md` first.

## Last session (2026-11-12)

- Interviewed owner, wrote the plan, `CLAUDE.md`, roadmap and decision log.
- Installed Godot 4.7.2, godot_voxel 1.7 (GDExtension) and GUT 9.7.1 (`tools/setup.sh` reproduces this).
- Project skeleton, unit tests (7 passing), scenario + screenshot harness, debug console registry, tool scripts.
- All four Phase 0 spikes passed; results and budgets are in `DECISIONS.md`.

## Known issues / open questions

- Debug console has no on-screen UI yet (registry only); add the overlay when the first HUD is built (Phase 2 or 5).
- `tools/run_mp_test.sh` does not exist yet (Phase 3); `spikes/run_netdig.sh` is the pattern to copy.
- `tools/screenshot.sh` opens a real window on the desktop for a few seconds (no Xvfb installed).
- Dig key default (`E`) is an assumption; confirm with owner at Phase 4.
- Owner has not play-tested anything yet — nothing playable exists before Phase 2.
