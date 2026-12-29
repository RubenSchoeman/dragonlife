# Climbing (side branch `feature/climbing`, 2026-12-27)

Owner request: "I want to make the dragon able to climb any surface. Trees
included." Owner's choice of controls (2026-12-27): **automatic on steep
surfaces**. Walk or fly into anything steeper than the walkable slope while
holding forward and the dragon grabs on and crawls with WASD. Jump/flap pushes
off and descend drops. Climbing slowly uses stamina; at zero the dragon slips off.

This replaces the old tree cling (Phase 7: hold the bite key near a trunk to
hang there, unable to move). Climbing uses the existing `DragonMode.CLING`, so
the network state, the move check's climb smoothing and the human player's
climbing keep their meaning.

## What counts as a surface

Two sources, and the nearer one wins:

| Source | How it is found | Normal |
|---|---|---|
| Anything solid on the terrain layer: voxel terrain (cliffs, cave walls and roofs, dug pits), ancient trees, castle walls, farm buildings, ice patches | Rays from the body's centre (`Dragon._climb_surface`) | The hit's normal |
| Plain trees (forest trunks, which have no collision) | `FloraFinder.nearest_trunk` → a vertical cylinder of radius 0.4 × scale from the base to `trunk_height` × scale | Flat, out from the trunk's axis |

A surface is a plain dictionary `{gap, normal, out, top}`, the same shape the
human's `ClimbRules` uses. `gap` is metres past the body capsule's radius.
`top` is set for a plain trunk: the height its wood ends at, so the dragon
perches there instead of climbing into the leaves.

A roof contact (`_ceiling_hit`) counts only above the capsule's centre (`DragonClimb.is_roof`): sprinting up a slope, the physics sometimes reported the slope itself turned over at the feet as a ceiling, and the dragon grabbed it and turned round (owner's movelog 2026-12-29).

The body also counts the wall it was pressed against in its last move
(`CharacterBody3D.get_wall_normal`, gap 0). Walking into the curved foot of
a dug wall, the capsule touches it below where the centre's rays reach.

Rays only run while they can matter: every tick while climbing (toward the
held surface, a little above and below it, and forward), and one forward ray
while walking or flying with forward held (`DragonClimb.wants_probe`). A
puppet (another player's dragon) casts one ray toward its facing while it is
in `CLING`, only to pose its body.

## Rules (`DragonClimb`, plain, unit-tested)

| Rule | Value |
|---|---|
| Grabs | Forward held (move.y > 0.3). The surface is steeper than the walkable slope (normal.y < 0.57, the body's `floor_max_angle` 55°) and within 0.8 m. The way it moves points into it (cosine ≥ 0.5). Not within 0.6 s of letting go. Not an egg, not swimming, not exhausted, not limp |
| Steps up instead | Owner play-test 2026-12-29 (`fix/movement-smoothness`: on rough hillsides it grabbed each bump, turned to face into it and reared up the "wall", a 180° spin to the eye). Walking or flying into a face that has a floor just over it (the same ledge ray, moved out by the gap), it does not grab when that ledge stands at most 0.75 × `leg_length` out of the slope under its feet (`DragonClimb.step_height`: the rise over the feet less what the ground under the feet, found by a ray, climbs over that distance; `is_step`). Walking, it hops up (`step_speed`: the full rise + 0.3 m) and stays in `GROUND` with its wings folded and its heading kept; flying, it just does not grab. Taller faces are walls as before |
| Holds | 0.15 m off the surface, pulled toward that gap at 4/s (at most 3 m/s). No gravity |
| Crawl | Forward/back go up and down the surface ("up" is the world's up laid on it; under a roof it is the way the dragon faces), and A/D go across. The speed is `climb_speed` (DragonDef, 3.5 m/s for an adult, scaled by growth like the other speeds), with sprint × 1.6 |
| Faces | Into the surface: the yaw turns toward −normal (flat) at the ground turn rate, so the dragon goes round a trunk as it moves sideways |
| Tops out | The surface under it becomes a floor (normal.y > 0.64) → `GROUND`. Pressing up at a ledge, a mantle hop. A ray looks down just past the wall's face from the top of the capsule, and finds a floor within two half-heights of the feet (not on a plain trunk). It hauls itself up (since `feature/gecko-climb`, owner play-test: the old ballistic hop was too snappy): straight up at 0.8 × its climb speed, pressed to the wall, until the feet are 0.3 m over the ledge, then on onto it at 2 m/s, still in `CLING`, then `GROUND` (`DragonClimb.haul`) |
| Perches | On a plain trunk, it climbs no higher than `top` − 0.5 m |
| Lets go | Flap pushes off (3 m/s out, 3 m/s up, mode `AIR`; keep flapping to fly). Descend drops (1 m/s out). The surface is lost (gap > 1.8 m) → `AIR`. Exhausted or limp → it slips off |
| Bite near a trunk | Still grabs it (as before, so an old habit works), now as a climb that needs no held key |

## Stamina and food

Two new `VitalsActivity` values, appended so old indices keep their meaning:
`CLIMB` (`climb_stamina` 7/s, drain × 1.4) and `CLIMB_SPRINT`
(`climb_sprint_stamina` 12/s, drain × 1.7). Holding still on a surface is
`HANG`: `hang_stamina` 1.5/s, so a dragon cannot hang on a cliff forever, but
nearly. For `CLING` the activity reads the full speed of the motion, not the
flat speed, because a climb is mostly vertical.

## Server check

`Dragon.move_refusal` adds "climbing while exhausted": once the server has
known for `FLAP_GRACE` that the dragon is exhausted, a report that is still in
`CLING`, both before and after, with a smoothed climb over 0.5 m/s is refused. Climb speed is far
under the dragon's flying top speed, so the distance check needs nothing.

## Look

The animator gets `climb_pitch` (the angle between the surface normal and
up: π/2 on a wall, up to 2.0 on an overhang), `climb_move` (the motion over
the surface in body space, Vector2(across, up the body), from
`ClimbPose.motion_on`, so the pull toward the wall does not count) and
`climb_reach` (the capsule radius + `HOLD`: how far the surface is from the
body's axis). A puppet finds the normal with one ray forward, or faces into
a plain trunk (no collision). The body pitches to `climb_pitch` about its
pivot, so the belly faces the surface.

Owner request 2026-12-28 (side branch `feature/climb-anims`): make it look
more realistic. Before, the feet aimed at the standing ground plane, about
0.5 m inside the wall; the body stood a leg's length off; every crawl
direction played the forward walk; the tail drooped into the wall. Now
(`ClimbPose`, plain, unit-tested; layered in by `_cling`):

| Part | Pose |
|---|---|
| Body | Drawn 0.2 m off the surface (`BELLY_GAP`): `body_shift` along the pitched belly by `hug` = reach − body radius − gap. The collision body stays where it is |
| Legs | Turned out from the body 0.8 rad (`SPRAWL`, lizard-like elbows and knees); the ankle aimed by the same two-bone IK so that, turned out, the foot lies on the surface (`ankle_height`) |
| Crawl | Diagonal pairs (fl+hr, then fr+hl), 65 % on the surface, strides 1.25 × the walk's rate at the same speed. A planted foot slides against the way the body moves over the surface (up, down, across, or any mix); a lifting foot clears it by 0.16 leg lengths and reaches ahead again. Across the surface the foot goes by turning the leg further out or in: the angle `atan` of the foot's place over the leg's height above the surface (`turn_out`), and a planted foot travels across at most half as far as the sprawl puts it out (`ACROSS`), so it never comes in under the body; the steps are capped in an ellipse (`step_cap`: 0.4 leg lengths along, that across) and the strides quicken to match, so a planted foot keeps still (`stride`). Still: all four planted, no stride |
| Spine | Bends side to side once a stride (chest 0.14 rad, hips 0.6 of it the other way, the tail's root follows), like a lizard |
| Off | The walk's sway, bob, shoulder swing and head nod |
| Tail | Hangs under gravity: along the wall just clear of it (`TAIL_CLEAR`), off a roof under an overhang; 85 % of its droop gives way; sways more with the crawl |
| Neck and head | The raised neck lies along the surface (the old lean compensation), the head 0.15 rad off it |
| Wings | Folded, as before |

## Tests

- Unit `test_dragon_climb.gd`: grabs (steep, close, facing, forward held, not
  on a floor or a gentle slope, not in the cooldown), crawl velocity up a wall,
  across, under a roof, tops out on a floor, mantle hop at a lip, perch at a
  trunk's top, push off, drop, slip off when exhausted, trunk surface maths,
  stamina activity.
- Unit `test_climb_pose.gd`: the rules (diagonal pairs, the slide against
  the motion up, down and across, lift only in the swing, motion over a
  wall, gravity and the tail), and the animator's pose by forward kinematics
  of the rig: the feet on the wall hanging and crawling (planted within
  0.25 m of the ankle's rest height off it, lifted ones clear), the belly
  0–0.45 m off it, the knees out, tail and head off the wall, the spine's
  wave, no stride hanging still, nothing changed on the ground.
- Scenario `dragon_climb`: a dragon digs a 10 m shaft round itself (`climb
  pit`), walks into its wall and climbs out over the lip in one go (about
  3.5 s). Rested, it climbs a 17 m pine to its perch, pushes off with flap and
  lands. Teleported into the shaft in the air, it flies into the wall, grabs it
  and drops with descend. The move check refuses nothing. Screenshots `wall`,
  `top`, `tree`.
  Then crawls down and across the shaft's wall. Screenshots also
  `wall_down`, `wall_across`, `wall_hang`, `wall_side`, `tree_side`.
- Scenario `hunt`: a bite near a trunk still grabs it; descend lets go.
- Console: `climb` (state, surface), `climb pit [depth]`.

## Gecko climbing (`feature/gecko-climb`)

The look steers the crawl, the body faces its heading along the surface,
roofs are held upside down, the feet follow curves, the camera rolls with
the body, the head follows the aim, and a still climber rests and can sleep:
see `docs/design/gecko_climb.md`, which overrides "Crawl", "Faces", "Lets
go" (off a roof) and `HANG` above.

## Later (not this branch)

- NPC dragons do not climb: `Dragon.climbs` is set only for the player's own
  dragon (`CombatService.attach`), so NPC pilots walking into walls behave as
  before.
- Big cats and humans keep their own climbing (`cat_climb.gd`, `ClimbRules`).
