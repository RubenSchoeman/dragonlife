# Performance

The one place for performance work: the target, how to measure, what was measured, the ranked list of things to fix and what is next. A fresh session starts here. Update it as you work, not only at the end.

## Target

Owner (2026-12-30): "I want my current specs to be the recommended in order to play the game at max visual details."

So: **at the highest video options, 1920x1080, on the computer below, a steady 60 frames a second** (every frame under 16.7 ms).

| Part | This computer |
|---|---|
| Graphics card | NVIDIA GTX 1080 Ti, 11 GB (driver 580.196.07) |
| Processor | AMD Ryzen 7 5700, 8 cores / 16 threads, up to 4.65 GHz |
| Memory | 32 GB |
| Disk | NVMe |
| Display | 1920x1080 at 60 Hz (two of them; the game on one) |
| System | Ubuntu 24.04, KDE on X11 |
| Highest options | quality high (sun shadows, 2x anti-aliasing), view distance 150 % (3072 m), tree distance 3072 m; what the owner plays at, fullscreen with vsync |

Clock speed of one core matters most: see "What limits the game".

## How to measure

`tools/perf_heavy.sh <label> [options]` opens a 1920x1080 window for about a minute per situation. Nobody may play or run tests meanwhile (it refuses to start beside another game). It never touches the player's saves or options: it plays the seed of the owner's world unsaved, with a user folder of its own (`out/perf/userdata`).

- Situations and options: the head of `tests/perf/heavy.gd` (`--only=flight,storm`, `--off=shadows,trees`, `--vsync`, `--shots`).
- Results: `out/perf/<label>/heavy.json` (`notes`, one entry a situation), `log.txt`, `usage.csv` (processor threads and graphics card each second).
- Every situation waits until trees, grass and terrain have loaded (owner: trees must finish spawning before a measured flight starts).
- Vsync is off, so a frame shows what it costs. **Over 16.7 ms a second** is the number the owner feels: each such frame is a missed picture.
- `tests/perf/frame_probe.gd` splits each frame: `process` (game scripts and the voxel engine), `deferred`, `draw` (the renderer, with any wait for the graphics card), `physics`, `other`.
- Compare only runs made the same day with the same script, two of each.
