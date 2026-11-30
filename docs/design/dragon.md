# Dragon controller (Phase 2)

Goal: a dragon the player can walk, fly, glide and swim with, seen from a 3rd-person camera, with a code-built model and code-driven animation. Built so Phase 3 (networking) can run the same movement code on server and client.

## Overview

```
Input actions + camera ──► PlayerController ──► DragonInput (plain data)
                                                     │
DragonDef (content/dragons/*.tres) ──► DragonMotion.step(input, surroundings, delta)   plain rule class
                                                     │ velocity, heading, mode
                                             Dragon (CharacterBody3D) ── move_and_slide
                                                     │ state
                              DragonModel (client only): DragonRig ─► skeleton + skinned mesh
                                                         DragonAnimator ─► bone rotations each frame
DragonCamera (client only) orbits the dragon
```

| Class | Kind | Job |
|---|---|---|
| `DragonDef` | Resource | Body proportions, colours and movement numbers for one dragon type |
| `DragonInput` | plain data | What the player (or a bot, or the network) wants this tick |
| `DragonMotion` | plain rules | Movement: modes, speeds, turning, gravity, flapping, gliding, swimming |
| `Dragon` | CharacterBody3D | Thin wrapper: gathers surroundings, calls `DragonMotion`, moves the body |
| `DragonRig` | plain data | Bone list (names, parents, rest positions) from a `DragonDef` |
| `DragonMeshBuilder` | plain | Builds the skinned low-poly mesh arrays for a rig |
| `DragonAnimator` | plain rules | Bone rotations and body lean from the movement state |
| `DragonModel` | Node3D | Skeleton3D + MeshInstance3D; applies the animator's output |
| `DragonCamera` | Camera3D | Orbit camera with zoom and terrain collision |
| `PlayerController` | Node | Reads InputMap actions and the camera, fills the dragon's `DragonInput` |

**Networking readiness.** `DragonMotion.step(input, on_floor, submersion, delta)` only depends on its own state, the input and two facts about the surroundings (standing on something; how deep the feet are under water). The server will run it for every dragon; the owning client runs the same code for prediction. Bots and scenarios write a `DragonInput` directly.

## Controls

All through InputMap actions (`InputDefaults`); mouse-look is mouse motion.

| Action | Default | On the ground | In the air | In water |
|---|---|---|---|---|
| `move_forward/back/left/right` | W S A D | Walk that way, relative to the camera; the body turns to face it | Turn toward that direction; `move_back` brakes | Swim that way |
| `sprint` | Shift | Run | Fly faster while flapping | Swim faster |
| `flap` | Space | Take off | Hold to flap (climb); release to glide | Rise; at the surface take off |
| `descend` | C | — | Dive | Swim down |
| `zoom_in` / `zoom_out` | Mouse wheel | Camera distance | | |
| `toggle_freecam` | F3 | Switch between the dragon and the free-fly debug camera | | |

Mouse moves the camera around the dragon. The dragon's head follows the camera direction (the camera's resting angle, slightly above and behind, counts as looking level); the body only turns when a move key is held. So standing still and moving the mouse looks around with the head only.

## Movement rules (`DragonMotion`)

Three modes. All numbers are fields of `DragonDef`.

**Ground.** Speed goes toward walk or run speed in the wanted direction; the body turns toward it at a limited rate. Gravity holds the dragon on slopes. Walking off an edge keeps ground mode for a short grace time (so small steps do not open the wings), then switches to air.

**Air.** Deliberately simple ("arcade"), not real aerodynamics:

- *Flap held:* vertical speed goes toward the climb rate (with `descend` also held: a slow controlled descent). Forward speed goes toward flap speed if a move key is held, otherwise toward zero (hover and vertical take-off).
- *Flap released:* glide. Forward speed goes toward glide speed, vertical speed toward a slow sink. A glider cannot stop in the air.
- *Dive (`descend`):* fast sink, speed builds up to dive speed.
- *Swoop:* speed above glide speed fades slowly, and while it lasts it reduces the sink or even lifts the dragon, so a dive can be traded for height.
- *Zoom climb* (2026-11-16, owner request): gliding upward faster than the glide, drag is multiplied by `zoom_drag` (0.3; eased in between one and two glide speeds), so a pull-up out of a dive or stoop keeps its speed much longer. Gravity still slows the climb and drag stays above zero, so no dive and climb gains height for free. The *Sleek Wings* upgrade (group `zoom`, −12 % a rank) lowers `zoom_drag`.
- *Drift* (2026-11-16, owner request; not an upgrade): in the air the horizontal path does not snap to the heading; the angle between them shrinks by e every `air_drift` seconds (0.45 s, a `DragonDef` field; owner play-test: 3× the first 0.15; scaled down below glide speed so hovering stays exact; never more than 0.6 rad). A full bank at glide speed slides about 34° wide (the 0.6 rad cap). Speed is kept. `DragonMotion.drift_scale` multiplies it (console `drift <ratio>`, this machine only). The path direction lives in `velocity`, which is already networked, so no new state.
- *Brake (`move_back`):* slow, steep descent for landing. In the air `move_back` never turns the dragon round.
- *Stall:* gliding far below glide speed (just after stepping off a cliff) drops faster until speed has built up.
- Touching the ground lands. Touching deep water starts swimming.

**Swim.** Buoyancy holds the body at float depth at the surface. `descend` swims down, `flap` swims up and, at the surface, takes off.

**Stamina hook.** `DragonMotion.flap_allowed` (Phase 5 sets it from stamina) and the output flag `flapping` (Phase 5 charges stamina for it). When not allowed, the flap key does nothing and the dragon glides.

**Size.** Dimensions and speeds come from `DragonDef`; growth stages (Phase 8) will scale them. Not done in Phase 2.

## Body, collision and loading

- `Dragon` origin is on the ground under the body centre; forward is −Z.
- Physics layers: 1 = terrain, 2 = creatures. The dragon is on 2 and collides with 1.
- Collision is one upright capsule around the torso. Neck, tail and wings do not collide (they can poke into cliffs and trees) — cheap, and good enough until combat needs hit shapes.
- Terrain collision only exists near a viewer and arrives slightly after the mesh. The dragon does not move while the terrain around it is not loaded (`World.is_collision_ready`), so it cannot fall through at spawn or after a teleport.
- Physics runs at 60 Hz. Physics interpolation is on for the dragon only, so it moves smoothly at higher frame rates; the world and cameras are excluded.

## Model

`DragonRig` places about 30 bones from the `DragonDef` proportions: hips, chest, three neck bones, head, jaw, five tail bones, three bones per wing, three per leg. All bones rest with no rotation, so animating is plain "rotate around X/Y/Z of the model".

`DragonMeshBuilder` makes one mesh with one surface (one draw call per dragon): a six-sided tube along tail–body–neck–head, prisms for legs and wing arms, two-sided triangles for the wing membranes, small spikes for horns and back ridge. Every vertex follows exactly one bone; a ring of the tube follows the bone at that point, which gives smooth bending. Colours are vertex colours from the `DragonDef`. Flat shading comes from per-triangle normals.

An adult is about 9 m from nose to tail tip, wingspan about 14 m.

## Animation

`DragonAnimator` is a plain class: `update(delta, state)` fills a table of bone rotations plus body pitch, roll and bob. No animation files.

| Part | Behaviour |
|---|---|
| Legs | Cat gaits (`DragonGait`, owner request 2026-11-26): a prowl when walking (one foot at a time: hind left, fore left, hind right, fore right; at least two feet down) and a mild house-cat rotary gallop when running (hind left, hind right, fore right, fore left; feet down 38 % of the stride, two short moments in the air), blended from walking to running speed. Walking (play-test 2026-11-26: the walk looked stiff; the feet slid ~3 m a step and floated at the ends of the swing): each foot has a path (planted on the ground while the body passes over it, rolling onto its toes, then lifted forward with its toes curled under) and the leg bends to reach it (two-bone IK in the leg's plane, `DragonAnimator._walk_leg`); the walking stride is ~2 leg lengths so a planted foot can stay put (~1.7 strides/s at 5 m/s). Galloping: the leg swings from the hip; the planted foot sweeps back evenly, the leg lifts, folds and reaches forward. Blended by the run amount. Stride length grows with speed and scales with leg length (a hatchling steps faster). Paddling in water; tucked in the air |
| Wings | Folded on the ground and in water (turned down the flank, zig-zagged, and scaled to 60% so they sit against the body); spread to glide; flap cycle while flapping |
| Tail | Sways; swings out in turns; trails in flight |
| Neck and head | Follow the camera direction within neck limits; neck stretches forward in flight |
| Body | Pitches with climb/dive, banks into turns, bobs when walking and swimming. Walking: the shoulders swing round with the fore legs (chest yaw ±0.06 rad, the neck keeps the head on line) and the body leans onto the side bearing the weight (±0.03 rad). Galloping: the back bends a little (chest against hips, ±0.06 rad, arched as the legs gather), the body rocks nose up and down (±0.05 rad) and rises once a stride; the neck takes out the bend and most of the rock, the tail sways less and dips with the back |
| Head nod | The head nods with the stride so it looks heavy (owner request 2026-11-26): down as a fore foot lands, twice a stride walking (±0.07 rad), once a stride galloping (±0.16 rad), shared down the neck with each bone a little later than the one before; none standing, flying, swimming or eating |
| Wing streaks | `WingStreaks` (child of `DragonModel`): a thin white camera-facing ribbon trailing each wing tip, fading over `StreakRules.length` (0.45 s). `StreakRules.amount` ramps it in from 1.8× to 3× glide speed (path speed) or from 1.0 to 1.5 g of turn load (turn rate × speed / gravity, only at flying speed). Drawn from the animator's fields, so puppets and wild dragons streak too. Tuning: static vars in `StreakRules`, console `streaks` |

Feet are not pinned to the ground (no IK), so they slide a little on slopes. Acceptable for now.

## Camera

Orbits a point above the dragon's back. Mouse = yaw and pitch, wheel = distance. A ray from the dragon to the camera pulls the camera in front of terrain. The free-fly camera stays as a debug tool (`freecam` command, F3) and is what the Phase 1 scenarios use.

### First-person view (owner request 2026-11-24)

Zoomed in all the way, one more wheel step in puts the camera on the dragon's head (`DragonModel.eye_position`: on the nose, 0.9 of the way to the snout tip, just over the snout, carried by the head bone, so it bobs and turns with the neck; play-test 2026-11-24: between the eyes the camera clipped into the head); wheel out goes back to the closest orbit. Not for an egg or a human. The look yaw and pitch keep their meaning (pitch level = `REST_PITCH`), so the controls, flight steering by look pitch, aim dot, bite and dig are the same as in third person. The view only turns as far as the head turns on the neck (`FirstPersonRules`, `DragonAnimator.LOOK_YAW_MAX` = 1.9 rad each side): the mouse stops there, and when the body turns the view is carried along. Backing up (S) the dragon turns round toward the back of the look; the look then stays put (or it would chase the body round), and the view shows straight ahead like the drawn head. Pitch keeps the camera's own limits (the look pitch steers a dive). No roll with a bank. Scenario `first_person`.

## Debug commands

`freecam [on|off]`, `dragon` (mode, speed, height), `tp` and `findbiome` now move the dragon (or the free camera when it is active), `flapallowed <on|off>`.

## Tests

- Unit: `DragonRig`, `DragonMeshBuilder`, `DragonAnimator`, `DragonMotion`, `InputDefaults` (also fails if any file in `src/` reads keys directly).
- Scenarios: `dragon_walk` (walk, turn, head-only look), `dragon_flight` (take off, climb, glide, land), `dragon_swim` (float, swim, dive under, take off from water, wade ashore), `dragon_model` (screenshots of poses). Scenarios drive the dragon by writing `dragon().input`; `camera()` switches to the free camera.

## High detail (trial, 2026-11-30)

`DragonDef.detail` 1 swaps `DragonMeshBuilder` for `DragonDetailBuilder` on the same `DragonRig`: nothing else changes (animator, mouth and eye frames, parts torn off a dead dragon). The body is lofted through the low-poly builder's spine stations with a cubic curve, 18 points round and 5 rings between stations; every ring row is a row of scales laid like roof tiles (rear edge lifted, a point over the row behind, alternate rows half a scale round), over a dark closed skin; the belly has square plates. Spine vertices follow two bones (the stations either side), everything else one. Spikes are curved cones (`_thorn`), limbs round tapers (`_taper`, `_scaly_taper`). Colours are still per vertex; the material is a little glossier. Only the splinter dragon uses it. Cost and what is still to do: `docs/DECISIONS.md`, "the splinter dragon". Check with `tools/screenshot.sh splinter_look` and `test_dragon_types`.
