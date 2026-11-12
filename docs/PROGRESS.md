# Progress

## Resume prompt

Paste this after `/clear` to continue:

```
Continue DragonLife. Read docs/PROGRESS.md first. If I have given play-test feedback on Phase 1 (world generation, design: docs/design/world.md) or Phase 2 (dragon controller, design: docs/design/dragon.md), apply it first. Then start Phase 3 (networking core): read Phase 3 in docs/ROADMAP.md and the "Findings to carry forward" lists in docs/DECISIONS.md, write docs/design/networking.md first, then work through the Phase 3 tasks in order, testing (tools/check.sh) and committing each one. Tell me when to clear the context again.
```

## Current phase

**Phase 2 — Dragon controller: all tasks done, waiting for the owner's play-test.** Phase 1 is also still waiting for its play-test. Next is Phase 3 (networking core), not started.

## Next task

1. Owner play-tests Phase 1 and Phase 2 (checklists below) and gives feedback.
2. Apply feedback. Dragon tuning is all numbers in `src/dragon/dragon_def.gd` / `content/dragons/fire.tres`; the look is `dragon_rig.gd`, `dragon_mesh_builder.gd`, `dragon_animator.gd`; the camera is `dragon_camera.gd`.
3. Start Phase 3: write `docs/design/networking.md`, then server / client / host startup paths.

## Phase 2 play-test checklist (owner)

Run `tools/run.sh` (another world: `tools/run.sh -- --seed=5`). Click to capture the mouse, Esc to release.

Controls: mouse = look, W A S D = move, Shift = run / fly faster, Space = take off and flap (hold), release Space = glide, C = dive (in water: swim down), S in the air = brake, mouse wheel = zoom, F3 = free camera.

- [ ] Stand still and move the mouse: does the head look around while the body stays? Feels right?
- [ ] Walk and run (Shift). Speeds right? Turning too slow or too fast? Does the leg animation look acceptable?
- [ ] Hold Space to take off; hold W + Space to fly; release Space to glide. Is the glide too floaty or too short (now 8 m forward per 1 m down)?
- [ ] Glide down a mountain, dive with C and pull out. Hold S to brake and land. Is landing easy enough?
- [ ] Steering in the air (the dragon turns toward where the camera looks while W is held): good, or would you rather steer differently?
- [ ] Swim: walk into the sea, swim, C to go under, Space at the surface to take off.
- [ ] The dragon's look: shape, size next to trees, colours, folded wings, flapping.
- [ ] Camera: distance, height, behaviour near cliffs and in caves.
- [ ] Any stutter or jitter of the dragon or camera while moving?

Pictures without playing: `tools/screenshot.sh dragon_model` (every pose), `dragon_flight`, `dragon_swim`, `dragon_walk` → `out/`.

## Phase 1 play-test checklist (owner)

F3 switches to the free camera (WASD, Space up, C down, Shift fast) — or just fly the dragon.

- [ ] Fly over forest, plains, desert, swamp, coast, snow and volcanic land. Do they look different enough? Are biomes too small or too large (now roughly 1 km patches)?
- [ ] Mountains and valleys: good shapes? Too steep, too tall, too rare?
- [ ] Find a cave mouth and go inside. Big enough for the dragon? Too many or too few?
- [ ] Sea and lakes look acceptable?
- [ ] Trees, bushes, rocks: density and size right next to the dragon (about 9 m long)?
- [ ] Does the frame rate hold while flying fast?

There is no on-screen console yet, so biomes cannot be jumped to in a normal run; screenshots of each are produced by `tools/screenshot.sh biomes` and `tools/screenshot.sh flora` in `out/`. Day and night: `tools/screenshot.sh daynight` (a full day takes 20 minutes in a normal run).

## Last session (2026-11-12, Phase 2)

- `docs/design/dragon.md` written.
- Model: `DragonDef` (data, `content/dragons/fire.tres`), `DragonRig` (31 bones), `DragonMeshBuilder` (one skinned mesh, about 400 triangles), `DragonModel`.
- Animation: `DragonAnimator` (walk, run, flap, glide, bank, dive, swim, tail, head-look, folded wings), all in code.
- Movement: `DragonInput`, `DragonMotion` (ground, air, swim rules), `Dragon` node, `PlayerController`, `DragonCamera`.
- Main scene now spawns the player's dragon; the free camera is a debug tool (F3, `freecam`).
- New debug commands: `freecam`, `dragon`, `flapallowed`; `tp` and `findbiome` move the dragon.
- Stamina hook for Phase 5: `DragonMotion.flap_allowed` and `.flapping`.
- 79 unit tests and 11 scenarios pass (`tools/check.sh`). Fly-through performance unchanged (numbers in `DECISIONS.md`).

## Known issues / open questions

- No person has played Phase 1 or Phase 2 yet: all feel (speeds, turning, glide, camera) and looks were judged from tests and screenshots only. Jitter cannot be seen in screenshots.
- No on-screen HUD or console: the player cannot see speed, height or mode, and cannot type debug commands in a normal run. Add the console overlay with the first HUD (Phase 5), or earlier if play-testing needs it.
- Feet are not pinned to the ground (they slide a little, and the body does not tilt on slopes).
- Only the torso collides: neck, tail and wings pass through cliffs, cave walls and each other. Trees and rocks have no collision at all yet.
- Folded wings are a simple shape (scaled down, membranes do not pleat).
- Dragon size is fixed at adult; growth scaling comes in Phase 8.
- No splash, no underwater look, camera can go under water. Water in dug holes is not swum in (water comes from the terrain formula).
- No landing or take-off animation; landing fast just slides to a stop. No fall damage (vitals are Phase 5).
- Worst frame during fast flight is 13–16 ms, over the 8 ms target set in Phase 0 (60 fps still holds). Left for the performance pass.
- Tiny dark specks and thin lines are visible on the terrain in screenshots; cause not found (possibly gaps between mesh cells).
- Caves are lit by ambient light like the outdoors; they should be dark (needs a design choice).
- Flora ignores digging (plants would float over a dug hole) — handle in Phase 4.
- Biome borders in the colour map are soft (32 m texels); thin beaches can look blurred.
- `tools/run_mp_test.sh` does not exist yet (Phase 3); `spikes/run_netdig.sh` is the pattern to copy.
- `tools/screenshot.sh` opens a real window on the desktop for a while (no Xvfb installed); `flythrough` takes about 80 s.
- Dig key default (`E`) is an assumption; confirm with owner at Phase 4.
