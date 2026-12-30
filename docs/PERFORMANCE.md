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
- One run a measurement is enough to rank; repeat only to compare a fix before and after. The computer rests between runs: `tools/perf_usage.py` waits until it has cooled and stops a run over 88 C (processor), 82 C (graphics card) or under 5 GB free memory.
- `PERF_SCENARIO=stress tools/perf_heavy.sh <label>`: how many things the game can take, in stages. `tools/perf_heavy_mp.sh <label> host|client`: multiplayer. `tools/perf_table.py <label...> [--parts]` prints runs side by side.

## Progress

- [x] Heavy situations, first pass (2026-12-30)
- [x] What the slow frames in flight are made of: one thing off at a time
- [ ] Castle and wildfire closer up
- [ ] Stress test in stages (owner request)
- [ ] Multiplayer: hosting, joining, players spread out
- [ ] As played, with vsync
- [ ] Not looked at yet: caves and digging, a raid on a nest, breath fights, the first minutes of a new world, long play (memory), 2560x1440

## Measured: the heavy situations (2026-12-30, `staging` at e988940)

One run each, milliseconds a frame. Frames over 16.7 ms a second is what is felt.

| Situation | Average | 99 % under | Worst | Over 16.7 ms a second | Graphics card |
|---|---|---|---|---|---|
| Standing over woods | 5.0 | 7.7 | 15 | 0 | 3.3 |
| Flight, 40 m/s | 9.5 | 24.0 | 48 | **10** | 3.1 |
| Fast flight, 75 m/s | 12.1 | 31.6 | 57 | **18** | 2.8 |
| Flight in rain | 11.2 | 27.7 | 44 | **17** | 3.4 |
| Flight in a storm | 11.8 | 28.6 | 134 | **15** | 3.5 |
| Walking pace in redwoods | 6.8 | 17.7 | 35 | 2 | 3.1 |
| Redwoods, foggy night | 6.5 | 12.7 | 17 | 0.1 | 3.7 |
| 60 animals and 6 dragons in view | 10.3 | 15.0 | 18 | 0.1 | 3.7 |

## What limits the game

One processor core (the main thread) is always full; the graphics card needs 3 to 4 ms of the 16.7 and is never the limit. Moving over land is the problem, not looking at it: every heavy situation holds 60 while standing.

Flight with one thing switched off (40 and 75 m/s, 25 s each):

| Off | Average ms (40 / 75) | Over 16.7 ms a second (40 / 75) |
|---|---|---|
| nothing | 9.3 / 10.9 | 9.6 / 15.3 |
| terrain collision | 7.3 / 8.7 | 3.1 / 7.3 |
| grass | 7.8 / 9.2 | 3.6 / 9.4 |
| trees | 6.1 / 6.9 | 3.3 / 7.9 |
| HUD | 5.5 / 6.4 | 2.9 / 8.3 |
| shadows | 8.2 / 10.6 | 7.0 / 15.7 |
| clouds | 9.4 / 12.7 | 9.8 / 19.1 (no gain) |
| anti-aliasing | 8.9 / 12.1 | 8.9 / 18.1 (no gain) |

These add up: a slow frame is several of them landing on the same frame.
