# Gecko climbing (side branch `feature/gecko-climb`, owner request 2026-12-28)

Owner request: "The climbing feels better. But I want to go even more
realistic with the climbing. Currently the dragon is not aligning with all
the curvatures of the world and it looks bad. The dragon must be able to hang
on the top of caves and act like geckos. I want the player's view to follow
the perspective of the dragon and it should work for 3rd person and 1st
person view. I also want to give the dragon's head way more range. I want the
dragon to also rest while not moving and clinging to the wall or ceiling."

Owner's answers (2026-12-28):

| Question | Answer |
|---|---|
| Camera roll | **Fully**, upside down on a ceiling, 3rd and 1st person |
| Head range | **Follows the camera's aim everywhere** (ground, air, climbing), far |
| Rest | Relaxed pose + stamina regained; **Z while resting = sleep**, time ×8 until Z again; food and water drain less asleep |
| Steering on a surface | **Look steers**: W crawls where the camera looks along the surface and the body turns that way (sideways head-first, down head-first, any way on a ceiling); A/D strafe |
| Sleep in multiplayer | **×8 only while every player is asleep** |
| What wakes it | **Z, or being hurt** (time back to normal); the move keys do nothing asleep |
| How much sleep helps | **Food and water drain × 0.5, stamina and health recover × 2** (health still only when fed and watered) |

This builds on `docs/design/climbing.md` (grab, hold, crawl, stamina, the
legs' gait). What is not said here stays as there.

## What is wrong today

- **One normal.** The body lies on the normal of one ray from the capsule's
  centre and the feet aim at a flat plane through it. On a curved wall, a
  bulge or a dug pit the feet float or sink and the body cuts through.
- **Pitch only.** The model's pose is the node's flat yaw, then a pitch and
  a roll on the pivot. The body can lie on a wall facing into it and on an
  overhang up to 2.0 rad, but not twist on a wall or lie flat under a roof.
- **No roofs.** `DragonClimb.grabs` refuses a roof ("reached only by climbing
  onto it"), nothing carries a climber from a wall onto the roof above it,
  and the gap is measured from the capsule's side, so a roof over the
  capsule's top reads as far away.
- **The camera** orbits in world space, and in first person it never rolls.
- **The head** gets the look as world yaw and pitch against the flat heading.
  Climbing, with the body pitched up the wall, those angles mean little, and
  the pitch limit is only 0.8 rad (`LOOK_PITCH_MAX`). Looking back past 2.5
  rad snaps the head forward.
- **Hanging still** costs 1.5 stamina/s for ever (`HANG`). There is no rest
  and no sleep.

## 1. The body follows the surface (task 2)

### The surface frame

While climbing, the dragon has a **surface frame**: `normal` (out of the
surface, smoothed) and `heading` (the body's forward, lying on the surface).
`DragonMotion` gets `climb_heading: Vector3` beside `climb_normal`.
`motion.yaw` still faces into the surface while climbing (set at once,
flat −normal; kept under a roof), so the node's yaw and the normal give the
old pitch, and the heading turns the drawn body about the normal. The
animator gets `climb_basis` (`ClimbPose.body_basis` in the node's frame)
and eases toward it (`CLIMB_TURN` 8/s); `pose_basis()` is the pivot's basis
(the model uses it, and the belly's shift).

`ClimbPose.body_basis(normal, heading) -> Basis` (plain): Y = normal, −Z =
heading. The model's pivot takes this basis (relative to the node's yaw)
while clinging, slerped in by `_cling`, instead of `climb_pitch`. On the
ground and in the air nothing changes. `climb_pitch` stays as a number for
the tail and the neck.

### Look steers

`DragonClimb.velocity` takes the look direction instead of "world up laid on
the surface":

- **W/S:** along `forward_on(normal, look)`, the look direction laid on the
  surface. When the look is nearly along the normal (looking straight at
  the surface), the camera's up laid on it, so there is never a dead spot.
- **A/D:** across, `normal × forward`.
- **Heading:** turns toward the way it crawls at the ground turn rate. Still,
  it keeps its heading, so looking round does not spin a resting dragon.
  Backing with S does not turn it round (as on the ground).

The look reaches the server as now, `input.look_yaw` and `input.look_pitch`.
**`look_pitch` may run past ±π/2** (over the top, yaw kept steady) so that a
look straight up a wall or along a ceiling has a steady yaw. `CombatRules.aim_ray`
and `AimRules` build the direction with the same formula, which holds for
any pitch. The client predicts its own crawl with the same rule, so the
move check sees the same path.

### Curves

- **Feet.** The animator casts a ray for each foot (4 rays, terrain layer,
  visual only, on every machine) from over the foot's place along −normal,
  and the leg's IK aims the foot at the hit, not at the flat plane. A miss
  falls back to the plane. Plain trunks use the trunk's cylinder in maths.
- **Body.** The body's normal is the average of the four foot normals
  (smoothed, about 0.15 s). Chest and hips pitch apart by the difference
  between the front pair's and the hind pair's normals, shared out over the
  spine bones, so the body bends over a bulge and into a hollow.
- **Server.** The held normal is the blend of the hits of its rays (toward
  the surface, up, down and to each side of it, forward, along the heading),
  those within `BLEND` 0.5 m of the nearest, weighted toward it, never the
  ground at a wall's foot (`DragonClimb.blended`), so the crawl's way and the
  hold follow the curve too and turn round an inside corner.
- **Done in task 2:** each foot's ray gives the animator `climb_feet` (how
  much further the surface lies there than the flat plane, ±0.4 leg
  lengths) and `climb_bend` (front pair's normal against the hind pair's,
  at most `BEND_MAX` 0.6 rad: the hips take half, the chest the rest); the
  body's normal is the held one blended with the four feet's. The reach the
  belly is drawn down by is a ray from the pivot along −normal, so under a
  roof the body is drawn up the capsule to it. Before the camera rolls
  (task 3), the look must turn up at a wall-to-roof corner; the rolling
  camera does that by itself.

### Corners and roofs

- **Gap from the capsule's surface.** `gap` is measured from the capsule's
  surface along the ray (`DragonClimb.capsule_extent(dir, radius, half_height)`),
  so a roof over the capsule's top counts like a wall at its side. The
  capsule stays upright (it is what collides with the terrain); under a roof
  the model is drawn at the roof, up the capsule.
- **Inside corners** (wall to roof, floor to wall, wall to wall): a ray along
  the heading finds the next surface within reach, and the frame turns onto
  it over about 0.3 s.
- **Outside corners** (round a pillar, over a lip that is not a floor): when
  the surface ahead is lost, a ray from just past the edge back under it
  finds the face round the corner, and the frame turns onto it.
- **Tops out** onto a floor (`normal.y > FLOOR_Y`) and **mantles** as now.
- **Grabbing a roof.** Flying or jumping up into a roof with forward held
  grabs it when the way it moves points into the roof (cosine ≥ `FACE`).
- **Letting go of a roof.** Flap pushes off along the normal, so down from a
  roof, not up into it. Descend drops.

### Network

`DragonState` gets the climb normal (2 bytes, octahedral) and the heading's
twist about it (half float, against `up_along`), 4 bytes, so a puppet lies
and steers like the owner without guessing from a forward ray (which no
longer points into the surface). `SIZE` 32 → 36, `PROTOCOL_VERSION` bump.

## 2. The camera follows the dragon (task 3)

`CameraFrame` (plain) keeps a **view up**: world up, or while climbing the
body's normal. It turns toward its target at about 4/s (slerp), so a curve
rolls the view smoothly and a corner in about half a second. Letting go, it
eases back to world up.

- **3rd person:** the orbit's yaw and pitch are kept *in the view frame*. The
  mouse turns them as now; the orbit point sits along view up over the back.
  On a ceiling the camera hangs below the dragon and the world is upside
  down. The terrain pull-in ray is unchanged.
- **1st person:** the eye on the head, looking along the view frame's look,
  rolled with it. The head limits come from the body frame (below).
- **The look sent to the server** is the world direction of the camera's look
  turned into `look_yaw`/`look_pitch` (pitch over the top where needed). The
  view frame itself is camera-only: the server never needs it.
- When the view up turns, the frame is carried round the shortest way and
  the orbit angles stay as they are in it, so **the look turns with the
  body**: behind a dragon walking into a wall the view comes round to look
  up it, and at a wall-to-roof corner on along the roof, with no turn of
  the mouse. Back at the world's up the frame settles to none and its angles
  become world angles again (the look does not jump). Done in task 3:
  `CameraFrame` (`RATE` 4/s), `DragonCamera.frame`, `look_angles()` (what
  `PlayerController` sends); the rolled orbit point is over the drawn body
  (its pivot and belly shift) along the view's up; while rolled, first
  person is not yet held to the head's reach (task 4) and a banked turn
  does not turn the view.
- No "keep the horizon level" option: the owner asked for full roll. Add one
  only if asked.

## 3. The head follows the aim (task 4)

The look is turned into the **chest's frame** (the node's yaw, the pivot's
pose, the spine's bend) before the limits, so a dragon on a wall, under a roof
or banking in the air turns its head toward where the player looks.

| Limit | Now | New |
|---|---|---|
| Yaw (each side) | 1.9 rad | **2.1 rad** (120°) |
| Pitch up | 0.8 rad | **1.3 rad** |
| Pitch down | 0.8 rad | **1.0 rad** |
| Gives up and faces forward | past 2.5 rad | past **2.8 rad** |

Done in task 4: `DragonAnimator.look_in(body, dir)` (the world look in the
drawn body's frame: the node's yaw times `pose_basis()`), fed by `Dragon`
from `input.look_yaw`/`look_pitch`; the old lean compensation is gone (the
frame already holds the lean). `Dragon.look_relative()` (flat) stays for
the rules that used it.

The neck takes more of the turn (0.25 per neck bone, 0.25 for the head) so a
far look bends the whole neck, not the skull alone. `FirstPersonRules` uses
the same limits and frame, so the first-person view still shows what the
head can see. Eating and biting still override the look as now.

## 4. Rest and sleep (task 5)

### Resting

Clinging and still (`speed < HANG_SPEED`) for `REST_DELAY` 1.0 s, not
exhausted, the dragon **rests**: new `VitalsActivity.CLING_REST`, no stamina
cost, stamina recovers at the normal rate, food and water drain × 1.0.
Moving again ends it at once. Before the second is up it is `HANG` as now.
On the ground standing still is already `REST`.

Pose: the belly settles onto the surface (gap 0.1 m), the legs draw in, the
head lowers onto the surface, the tail hangs and curls under gravity, slow
breathing.

### Sleeping

- **Z while resting** sleeps (the HUD shows "[Z] sleep" while resting). Z
  anywhere else is still the tail sweep. The server decides: the `tail` press
  goes to `DragonSleep` first; if it toggles sleep, no sweep.
- **Asleep:** new `VitalsActivity.SLEEP`: food and water drain × 0.5,
  stamina recovers × 2, health heals × 2 (only when fed and watered, as
  now). Move keys, abilities and flap do nothing. The mouse still turns the
  camera. Pose: head tucked along the body, eyes shut (the eye mesh scaled
  flat), very slow breathing.
- **Wakes** on Z, on being hurt (any damage), when it stops clinging (the
  surface is dug away) and on death. Saves do not keep sleep: a loaded dragon
  is awake.
- `DragonSleep` (plain, unit-tested): `can_sleep(mode, resting, egg, dead)`,
  `press(asleep, resting) -> asleep`, `wakes(damage, mode, dead)`.

### Time ×8

`SleepTime.speed(players, menu_speed) -> float` (plain): **8** when there is
at least one player and every player's body is a sleeping dragon; otherwise
the time menu's speed in singleplayer, 1 otherwise. A human player cannot
sleep, so a game with one never speeds up. The session works this out on the
server each tick, puts it in `clock.speed` and sends `sync_time` when it
changes (as the time menu does). Waking anyone returns time at once.

Only the clock runs ×8: day and night, weather, growth and ageing. Food,
water and stamina are per real second, so a sleep costs far less food per
game hour. The animals and the AI run at normal speed.

HUD while asleep: "Sleeping: time ×8 · [Z] wake", or in multiplayer
"Sleeping: time ×8 when everyone sleeps (1 of 3)".

### Network

Third flags byte: `FLAG3_RESTING`, `FLAG3_ASLEEP`, so a puppet shows the pose
(protocol 43). The owner learns it is asleep from its vitals copy
(`Vitals.FLAG_ASLEEP`), so its own prediction stops moving it too.

### Done in task 5

- `DragonMotion.still_time` / `resting()`; `Dragon.is_resting()` and
  `is_asleep()` (a puppet's from its state); `VitalsActivity.CLING_REST`
  and `SLEEP` (appended); `Vitals.asleep` (never saved; `damage` and `die`
  wake it).
- The tail key: `Dragon.sleep_pressed` instead of `tail_pressed` while
  resting or asleep; the server's `CombatService.toggle_sleep` (RPC
  `request_sleep`) decides with `DragonSleep.press`. Asleep, bite, claw,
  gust, the ability and the display do nothing, and the dragon steps with no
  input.
- `Session._sleep_tick` (server): wakes sleepers that let go or died and
  sets `clock.speed` from `SleepTime.speed`, sending `sync_time` in
  multiplayer when it changes. The time menu's clock label reads "x8 asleep".
- HUD: `Hud.sleep_line` over the aim dot ("Resting [Z] Sleep", "Asleep: time
  x8 [Z] Wake", or "...when everyone sleeps (1 of 3)" on the server; a
  client sees "Asleep [Z] Wake").
- Pose: the body settles 0.1 m nearer the surface and the head lowers 0.3
  rad resting; asleep the head tucks to −0.55 rad and stops following the
  look. The eyes do not shut (no eye mesh to close).
- Console: `sleep`; `climb` shows the heading, resting and asleep.

## Play-test fix (owner, 2026-12-28): the tail

Heading sideways and down a wall, the tail folded up off it, 2.4 m out at
its end: the hang read gravity's pull toward the head as "hang forward"
(`atan2(g.y, g.z)` with `g.z < 0`). Now `ClimbPose.tail_hang_of` uses
`|g.z|`, so the tail always lies back along the surface and lifts only as
far as gravity pulls it off (under a roof), and `tail_side_of` curls it
toward the ground heading across a wall (at most `TAIL_SIDE` 1 rad, shared
over the tail bones).

## Play-test fix (owner, 2026-12-28): topping out

Owner: "When climbing straight up onto a ledge the front legs lift off the
platform at the top and the dragon stands on its back legs for a moment. I
want the dragon to keep its front legs on the ground of the ledge."

Cause: through the hop over the lip the body stayed upright on the wall;
landed, the drawn lean eased back to flat over about half a second, and the
standing legs (which assume flat ground under the body) held the front feet
in the air.

Now, while it hops (`DragonMotion.mantling()`), `Dragon._tip_over_ledge`
tips the held normal from the wall (`mantle_wall`) onto the ledge's floor
(`mantle_floor_y`, from the ledge probe) by `ClimbPose.mantle_tip`: it starts
while the pivot is half a body length under the lip and lies flat once the
pivot is a leg's length over the floor. The reach the belly is drawn to goes
from the wall to the floor with it, so the front feet plant on the ledge.
The body and its lean turn 2.5 times faster while hopping (`MANTLE_TURN`).
The normal goes out in the state, so other players see the same.

## Play-test fix (owner, 2026-12-28): over a roof's edge

Owner: "when the dragon goes from hanging upside down and walking off a
ledge the front legs grab on to air and then the dragon starts shaking so it
affects the player view too."

Cause, measured on the test level's roof: past the edge the surface rays
(aimed by the held normal) found the roof one tick and its side face the
next. The held normal flipped 90° each tick. The heading ("up the face")
had no direction on the roof and went to zero, and the crawl turned back
and forth, so the body and the rolling camera shook.

Now:
- **The held normal turns smoothly round edges.** The surface found is eased
  (`EDGE_EASE` 12/s) and the held normal turns toward it at most `EDGE_TURN`
  8 rad/s (`DragonClimb.turn_normal`).
- **The heading is carried round with it** (`carry_heading`), so north under
  the roof becomes up the side face. `up_along` never returns zero.
- **The surface blend fades out smoothly.** Its weight falls to nothing at
  `BLEND`, now 1 m (it used to start at 20 %).
- **Bumps only count when the rays find nothing.** While climbing, the
  body's contacts with a wall or roof are used only as a fallback.
- **Last tick's hit spots count again.** They are measured from where the
  body is now, so both faces of an edge are in every tick's set.
- **A foot with nothing under it** reaches `EDGE_REACH` (0.4 leg lengths)
  past the plane, round the edge, instead of standing on air.

`gecko_climb` crawls off the roof's north edge through the player's camera.
It checks that the normal never jumps (at most one `EDGE_TURN` step a tick),
that at most 10 small turns back happen, each under 0.15 rad (they used to be
1.57 rad flips every tick), and that the heading is never zero. Screenshot
`edge`. A flutter of about 0.1 rad is left at the edge, eased again by the
camera and the drawn body.

## Play-test fix (owner, 2026-12-28): a slower top-out

Owner, after the fix above: better, but "too fast / snappy". The top-out
was a ballistic hop, about 2 m up in a fraction of a second, so the tip
onto the ledge was squeezed into that moment. Now the dragon hauls itself
over (`DragonClimb.haul`, `haul_time`):
- straight up at 0.8 × its climb speed (`HAUL_UP`), pressed to the wall at
  0.5 m/s (`HAUL_PRESS`), until its feet are 0.3 m over the ledge;
- then on onto the ledge at 2 m/s (`MANTLE_IN`), settling under gravity,
  for at most 0.8 s (`HAUL_FORWARD`).

The tip onto the ledge follows the slower rise. `MANTLE_TURN` is back down
to 1.5. Climbing out of the 10 m pit in `dragon_climb` takes 4.1 s (was
3.5 s).

## Tests

- Unit: `body_basis`, the look laid on a surface (and its fallback),
  averaged normals, `capsule_extent`, roof grab and push off, corner
  transitions in maths (`test_dragon_climb.gd`, `test_climb_pose.gd`);
  `CameraFrame` (turns, keeps the look); the look in the chest frame and the
  new limits; `look_pitch` over the top in `aim_ray`; `DragonSleep`,
  `SleepTime`, the new activities' drain and recovery; the state's
  normal and heading round trip.
- Scenario `gecko_climb` (test level, `roof_wall` + `roof`): climb the back
  wall, round the inside corner onto the roof's underside, crawl along it
  upside down steered by the look, rest (stamina rises), Z sleeps (clock rate
  × 8), a hit wakes it (× 1), sleep again and Z wakes it, then flap drops it
  down. Crawls round the pillar's corners. Screenshots in 3rd and 1st person,
  upside down. The move check refuses nothing. Then in the real world in a
  cave (`dragon_climb` stays as it is).
- Quick check: `tools/check.sh gecko_climb test_level_climb dragon_climb mp`.

## Console

`climb` shows the frame (normal, heading, resting, asleep). `sleep` toggles
sleep where it is allowed (for scenarios and play-testers).

## Not in this branch

- The ground pose does not roll with the slope across the body (only pitch,
  as now). Not asked.
- NPC dragons still do not climb, rest or sleep on walls.
- Sleeping on the ground or in the nest. The owner asked for sleep while
  hanging. A later branch could allow it.
