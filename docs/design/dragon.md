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
- *Eased heading* (owner play-test 2026-12-29, `fix/movement-smoothness`): a player's flight heading turns toward the look by `AIR_TURN_EASE` (8/s) of what is left each second, still within the air turn rate, instead of snapping to it each tick. A slow mouse sends 0–3 counts a tick, and the snapped heading made the bank (from the turn rate), the tail and the drawn heading jitter. Bots and NPCs (no `player_flight`) still snap. Scenario `air_turn_smooth` (test level, real renderer).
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

`DragonMeshBuilder` makes one mesh with one surface (one draw call per dragon): a six-sided tube along tail–body–neck–head, a closed five-sided tube for each leg, capped prisms for the wing arms, two-sided triangles for the wing membranes, small closed spikes for horns and back ridge, and scales (below). A vertex follows one bone (two at the knee and ankle and under a scale); a ring of the tube follows the bone at that point, which gives smooth bending. Colours are vertex colours from the `DragonDef`. Flat shading comes from per-triangle normals.

An adult is about 9 m from nose to tail tip, wingspan about 14 m.

### Scales and closed legs (side branch `feature/dragon-scales`, 2026-12-26, owner request)

**The problem.** Each leg was three separate open prisms (thigh, shin, foot) and the claws and horns open spikes. Prisms have no end caps, the shin's top ring was turned differently from the thigh's bottom ring, and the foot started 0.12 m off the ankle, so you could look into the leg at the knee, the ankle and the toe, and through it where back faces are culled (124 open edges on the legs of every dragon, `DragonMeshBuilder.open_edges`).

**Closed legs.** Each leg is now one tube of five sides: rings at the top of the thigh (inside the body), the knee, the ankle and the ball of the foot, capped with a point at both ends. Rings are shared between segments and turned the same way (a fixed side axis; the up axis never flips as the leg turns from down to forward at the foot; mirrored for the left legs). The knee ring follows thigh and shin half each and the ankle ring shin and foot half each (two bone weights), so the leg bends smoothly. Since a corner shared by two triangles always has the same bones and weights, the skin stays closed in every pose. A joint ring lies across the average of the bone coming in and the bone going out (fix/dragon-heel-gaps, 2026-12-28): it first lay across the chord from the station before to the one after, and at the hind heel's sharp V (the shin comes down and back, the foot goes forward) that tilted the ankle ring so both shin and foot left it forward; its back was then an open mouth seen from inside, and back-face culling showed the sky through the heel from behind. Every other prism (wing arms, jaw, club tail) got end caps and every spike a base, so the whole skin is closed: a unit test counts open edges over the far level and finds none.

**Scales.** Pointed triangular reptile scales, in the flat-shaded style (rule 8), no textures (owner play-test 2026-12-26: the first version, two-triangle shingles, was not liked; "more triangular"):

- Two sets, both built (owner play-test 2026-12-26 on the pointed scales: "smaller and more of them"): **small scales drawn near** (eight across, then seven; up to four rows a segment; lift 0.1 of the radius; three rows of six round each shin; about 365 triangles) and the **bigger set at middle distance** (as below; about 200). Each level is an index array over the same vertices, so it is still one draw call.
- The bigger set: over the back, flanks, neck and tail: on each spine segment from the neck back to the tail tip, one to three rows (rounded from the segment's length against a scale's width), six scales across the four upper faces of the tube, then five (staggered by half a scale). A scale's base sits on the skin on the head side; its point, toward the tail, stands off the body by 0.15 of the radius there and reaches 0.45 of a row over the next row, between that row's points. Round each shin, two staggered rows of five pointing to the foot. None on the head, belly or wings (the belly keeps its plain plates of colour).
- One flat triangle each. Colours come from the dragon's own: body colour, rows a little lighter and darker in turn, the scales down the middle of the back leaning 22 % toward the wing colour, the point 35 % darker. So every species, stage and hybrid (whose wings take the other parent's tint) gets matching scales with no new content fields.
- Each corner follows the two bones of its segment by how far along it lies, so scales stay on the skin as the body bends.

**Cost and detail levels.** Vertices go skin, bigger scales, small scales, in one surface (no extra draw call). Three index arrays (Godot mesh LOD): near = skin + small scales (fire adult 863 triangles), middle = skin + bigger scales (698), far = the skin (498; was 412 before this branch). Godot switches at about key × viewport width / 1.5 m: near → middle at key 0.04 × the body radius (`NEAR_LOD_FACTOR` 0.4 × the small scales' lift), middle → far at 0.096 × (`SCALE_LOD_FACTOR` 0.64 × the bigger scales' lift). Measured at 1280 px wide with one fire dragon: an adult draws 863 a pass to 30 m with the first factor tried (0.64 for both), 698 at 35 m, 498 from 45 m; a hatchling 863 at 5 m, 698 at 10 m, 498 from 15 m. With 0.4 an adult's small scales give way at about 20 m (30 m at 1920). The keys scale with the body, so young dragons switch nearer. The skinning pass runs over every vertex (about 1060 × 3 for an adult), which is small next to the terrain. Console `scales [on|off]` rebuilds every dragon (for measuring). Measured on a GTX 1080 Ti at 1280×720 (`tools/screenshot.sh`), pointed scales:

| Measure | Before | After |
|---|---|---|
| Triangles drawn, fire adult (near / middle / far) | 412 | 863 / 698 / 498 |
| Triangles drawn, other adults (near / middle / far) | earth 418, ice 417, water 416 | earth 867 / 704 / 510, ice 871 / 706 / 506, water 882 / 713 / 502 |
| `dragon_look` crowd, 24 animated adults 12–160 m (scales off / on), two quiet runs | 2.74 ms avg, 3.48 ms p99 | 2.75 / 2.75 and 2.88 / 2.85 ms avg; p99 3.47 / 3.52 and 3.77 / 3.57 ms; +5k triangles drawn (all passes), no extra draw calls |
| `perf_full` nest (player, mother, herd) | 1.72 ms avg, 3.38 ms p99 | pointed scales 1.86 / 3.60; with small near scales, the new fold and its blend 1.79 ms avg, 3.44 ms p99 |
| `perf_full` flight past a wild dragon | 1.77 ms avg, 3.85 ms p99 | pointed scales 1.81 / 3.93; with small near scales, the new fold and its blend 1.79 ms avg, 3.71 ms p99 |
| `dragon_look` crowd with small near scales (scales off / on) | | 2.85 / 2.86 ms avg, 3.72 / 3.86 ms p99 |
| `dragon_pose` (animator and skeleton, per dragon a frame; `perf_full` nest / flight) | 66.4 / 62.8 µs | 72.4 / 67.4 µs (the wing blends: six slerps a frame and the joint easing) |

The differences are within run-to-run noise (the same build's `perf_full` nest ranged 1.72–1.86 ms over this branch's quiet runs; a run while the owner's game was open on the same machine gave 2.13 ms, and one crowd run 3.24 ms, both discarded): the dragons' triangles are a small share of a frame. The first version (shingles, 290 triangles, scales drawn out to 190 m) measured the same: crowd 2.77 / 2.77 ms, `perf_full` 1.78 / 1.72 ms. Checked by hand that the far level works (one fire dragon in front of the camera, triangles drawn with it shown minus hidden): with factor 1.5 an adult drew 790 a pass at 30 m and 498 from 100 m; with 0.8, 790 at 35 m and 498 from 45 m, a hatchling 498 from 20 m.

### Folded wings (same branch, owner play-tests 2026-12-26)

The wings fold as a big bird's do after landing (an eagle's, a stork's): a flat Z along the flank. Second version; the first (directions picked by hand, the membrane turned into the body, 0.75 size) was still "weird": seen from the side, above and behind it sat short and high over the shoulders, the tips stopped mid-back, the membrane stood up as a flat panel and the bones poked up and out behind the shoulders. `WingFold` (plain rules):

- **Aimed at the body.** Each joint is aimed at a point on the body and keeps its bone's length: the elbow at the flank over the hips, the wrist at the flank in front of the shoulder (0.2 radii ahead), the tip over the hips at the root of the tail (see the layers below for the numbers). So the arm swings back along the side, the forearm folds forward against it (the elbow points back), the hand folds back again with the tip over the lower back, where the two tips nearly meet; a little above the body's middle; nothing sticks out sideways or up. The wing is drawn at 0.92 of its size folded (full size reaches past the chest). Aiming at points rather than fixed directions fits every species' and stage's proportions.
- **Layers, nothing through anything** (owner play-test 2026-12-26 on the bird fold: the sections clipped into one another; measured, the hand cut in through the arm by up to 0.14 body radii and its pleat crossed the arm's, 3 to 9 crossings a wing). Now the three bones lie like a staircase in cross-section: the arm lowest, against the body (elbow aim 1.1 radii out, 0.55 up); the forearm a step up and out (wrist aim 1.55 out, 0.85 up); the hand on top and outermost, its tip over the hips' outer edge (1.05 out, 1.25 up; it crossed in over the back before). The wing bones are slimmer (`WingFold.BONE_RADII` 0.18, 0.13, 0.09, 0.03 body radii from shoulder to tip; were 0.26, 0.19, 0.13, 0.03), and each pleat drapes over the outside of the layer under it (`CHORD_DIRS`: the arm's straight down, the forearm's and hand's leaning 0.15 and 0.4 outward). `WingFold.clearance` measures a posed wing: the smallest space between two bones' surfaces away from their shared joint, between a bone's surface and a membrane panel it does not border, and how many times a bone or a panel's edge passes through a panel. Every species at every stage, folded: bones at least 0.07 body radii apart, bones at least 0.1 radii off the pleats, no crossings (`WingFold.folded_pose`, unit test); posed in the scenario through a walk and a gallop and through take-off, landing and the display, likewise (at least 5 cm, 8.5 cm and none for an adult).
- **The membrane pleats.** One flat sheet cannot fold like feathers, so its trailing corners behind the elbow, wrist and finger are bones of their own now (`wing_<side>_trail_e/_w/_f`, children of arm, forearm and hand); folded, the animator moves them in (`DragonAnimator.positions`, `WingFold.pleats`) to a strip 0.08 of the chord wide under the bones, most of the way along them. The membrane follows the bones down against the flank (chord (−0.25, −1, 0.1)).
- **The wrist claw** points back along the forearm (forward when folded); it pointed up from the folded wing before.
- **Unfolding** goes through a half-open pose (`WingFold.half_rotations`: the arm raised out and up, the forearm forward and out, the hand still folded back along it), so the wing lifts up and out while it opens instead of swinging down past the legs (a straight slerp from folded to spread did that). Each joint's turn is split at the half pose in proportion to the two legs' angles (`half_split`), so it turns at an even pace. The joints overlap: shoulder 0–65 % of the change, elbow 18–83 %, wrist and membrane 35–100 %, each eased; folding runs backwards (membrane and wrist first, the shoulder settles last). A whole change takes 0.9 s (`FOLD_SECONDS`); no wing bone turns more than 0.15 rad in a 60 Hz frame (0.7 s through the half pose gave 0.31).
- Spread poses (gliding, flapping, the display) are unchanged: at fold 0 the blend gives the old rotations and the membrane corners rest where they always were.

Checked for every species at every stage and two hybrids (scenario `dragon_look`): the Z (arm back, forearm forward, hand back), the elbow by the hips, the wrist at the front of the ribcage, the tip over the lower back by the spine, elbow and wrist against the flank and a little above the middle, nothing up, the membrane pleated, and through a walk and a gallop (1.5 s each) every point of both wings clear of the thighs and shins and none of the bones inside the body (the membrane's corners tuck in, hidden). Take-off, landing, the display and its end: 0.9 s, joints in order, at most 0.15 rad a frame. Screenshots `<species>_<stage>_fold_side`, `_fold_top`, `_fold_back`; `fire_adult_unfold_200ms_…`, `_unfold_450ms_…`, `_fold_450ms_…` (side, top, back).

Near screenshots `<species>_<stage>_fold_side`, `_top`, `_back`, `_below`, and `fire_adult_walking_fold_…`, `fire_adult_galloping_fold_…` mid-stride. After the layering fix, measured while the owner's game was reported running (the run looked loaded; nothing that runs each frame changed): `perf_full` nest 2.04 ms, flight 2.11 ms; `dragon_pose` 87 / 81 µs; crowd scales on / off 3.67 / 3.71 ms.

Frame cost of the bird fold, measured while the owner's game was running on the same machine (which also inflated an earlier run to 2.13 ms): `perf_full` nest 2.10 ms, flight 2.16 ms; `dragon_pose` 82 / 77 µs a dragon (6 more bones, three pleat positions a wing). The crowd's scales-on against scales-off is unchanged in the same run (3.33 / 3.32 ms). A quiet re-measure is still to do.

Tests: `test_wing_fold` (folded points and rotations, the Z on every species, pleats, the half pose and its split, joint staging), `test_dragon_rig`, `test_dragon_animator`, `test_dragon_mesh_builder` (legs and the whole skin closed, scales last and symmetric, far level without them), `test_dragon_types` (every species), `test_part_rules` (spikes now have a base); scenario `dragon_look` (every species at every stage and two hybrids closed and scaled; close shots of the legs standing, walking, running and flying, and of the scales on the back, flank and tail for fire and ice, adult and hatchling; a line-up; the crowd measurement).

## Animation

`DragonAnimator` is a plain class: `update(delta, state)` fills a table of bone rotations plus body pitch, roll and bob. No animation files.

| Part | Behaviour |
|---|---|
| Legs | Cat gaits (`DragonGait`, owner request 2026-11-26): a prowl when walking (one foot at a time: hind left, fore left, hind right, fore right; at least two feet down) and a mild house-cat rotary gallop when running (hind left, hind right, fore right, fore left; feet down 38 % of the stride, two short moments in the air), blended from walking to running speed. Walking (play-test 2026-11-26: the walk looked stiff; the feet slid ~3 m a step and floated at the ends of the swing): each foot has a path (planted on the ground while the body passes over it, rolling onto its toes, then lifted forward with its toes curled under) and the leg bends to reach it (two-bone IK in the leg's plane, `DragonAnimator._walk_leg`); the walking stride is ~2 leg lengths so a planted foot can stay put (~1.7 strides/s at 5 m/s). Galloping: the leg swings from the hip; the planted foot sweeps back evenly, the leg lifts, folds and reaches forward. Blended by the run amount. Stride length grows with speed and scales with leg length (a hatchling steps faster). Paddling in water; tucked in the air |
| Wings | Folded on the ground and in water as a big bird folds them, a flat Z along the flank with the membrane pleated (`WingFold`, see "Folded wings" below); spread to glide; flap cycle while flapping |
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
