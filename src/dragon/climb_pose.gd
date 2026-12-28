class_name ClimbPose
extends RefCounted
## The maths of a climbing dragon's pose (docs/design/climbing.md, "Look"):
## the feet on the wall's plane, the legs sprawled out like a lizard's, a
## diagonal crawl that steps the way the dragon moves over the surface, and
## the tail hanging under gravity along the wall. Plain rules, no nodes.
##
## Body space is the animator's: forward -Z, up +Y (away from the surface
## while climbing), right +X. A climbing body is pitched by `climb_pitch`
## about +X (π/2 on a wall), so its belly (-Y) faces the surface.

## Diagonal pairs step together (fore left with hind right), as a lizard
## crawls up a wall.
const OFFSETS := {&"fl": 0.0, &"hr": 0.0, &"fr": 0.5, &"hl": 0.5}
## Share of a stride a foot holds on.
const DUTY := 0.65
## Each leg turned out from the body (rad): the elbows and knees stick out
## and the belly comes down near the surface.
const SPRAWL := 0.8
## The drawn body comes down to this far (m) off the surface it holds, its
## belly to the surface (the collision body stays where it is).
const BELLY_GAP := 0.2
## Strides come a little quicker than walking at the same speed (shorter,
## careful steps).
const RATE := 1.25
## How far a planted foot travels over the surface, at most (leg lengths).
const REACH := 0.4
## How far a planted foot travels across the body, at most, as a share of how
## far out to the side the sprawl puts it: below 1, so a foot never comes in
## under the body or crosses to the other side (fix/climb-legs).
const ACROSS := 0.5
## A lifted foot clears the surface by this much (leg lengths).
const LIFT := 0.16
## The spine bends side to side once a stride (rad, at the chest; the hips
## take part of it the other way).
const WAVE := 0.14
const WAVE_HIPS := 0.6
## How much of the tail's droop gives way to hanging under gravity.
const TAIL_HANG := 0.85
## Heading across a surface, the tail curls this far (rad) toward the ground.
const TAIL_SIDE := 1.0
## The tail never lies closer to the surface than this (rad off it).
const TAIL_CLEAR := 0.08
## A foot reaches at most this far (leg lengths) past or short of the flat
## plane for a hollow or a bump, and this far past it where nothing is under
## it (over an edge, round toward the face beyond).
const EDGE_REACH := 0.4
## The spine bends over a curve at most this much (rad, the chest against
## the hips: gecko_climb.md).
const BEND_MAX := 0.6
## Topping out over a ledge (0 = still on the wall, 1 = lying on the
## ledge): how far the body has tipped forward onto it, from the pivot's
## height against the ledge's floor. It starts tipping while the pivot is
## half a body length under the lip, so the chest goes over first and the
## front feet reach onto the floor; it lies flat by the time the pivot stands
## a leg's length over the floor (owner play-test 2026-12-28: it used to
## stand up on its hind legs at the top).
static func mantle_tip(pivot_y: float, floor_y: float, body_length: float, leg_length: float) -> float:
	return smoothstep(floor_y - body_length * 0.5, floor_y + leg_length, pivot_y)


## Resting, the body settles this much (m) nearer the surface and the head
## lowers this much (rad); asleep, the head tucks to this pitch (rad).
const REST_SINK := 0.1
const REST_HEAD := 0.3
const SLEEP_HEAD := -0.55
## Looking up the surface, the head lifts this much off it (rad).
const HEAD_UP := 0.15


## A leg's phase (0..1) in the crawl at `stride` (0..1).
static func leg_phase(stride: float, leg: StringName) -> float:
	return fposmod(stride - float(OFFSETS.get(leg, 0.0)), 1.0)


## The way the climber moves over its surface, in body space as
## Vector2(across, up the body): +x right, +y toward the head. Zero standing
## still. `velocity` is in the world; `normal` and `facing` as DragonClimb's;
## `heading`: the way the body faces along the surface (zero: up it).
static func motion_on(velocity: Vector3, normal: Vector3, facing: Vector3, heading := Vector3.ZERO) -> Vector2:
	if normal == Vector3.ZERO:
		return Vector2.ZERO
	var u := heading if heading != Vector3.ZERO else DragonClimb.up_along(normal, facing)
	var right := (-normal).cross(u).normalized()
	return Vector2(velocity.dot(right), velocity.dot(u))


## The climbing body's orientation (world): +Y out of the surface along
## `normal`, -Z along `heading` (laid on the surface), so the belly lies on
## it and the head points the way the body faces (docs/design/gecko_climb.md).
static func body_basis(normal: Vector3, heading: Vector3) -> Basis:
	var y := normal.normalized()
	var f := DragonClimb.heading_on(y, heading)
	var z := -f
	var x := y.cross(z).normalized()
	return Basis(x, y, x.cross(y)).orthonormalized()


## World down in the body's frame `body` (a basis in a frame whose up is the
## world's), for the tail's hang.
static func gravity_in(body: Basis) -> Vector3:
	return body.inverse() * Vector3.DOWN


## How far (m) out to the side of its leg's top a sprawled foot rests on a
## surface `height` (m) under the top.
static func foot_out(height: float) -> float:
	return maxf(height, 0.05) * tan(SPRAWL)


## The leg's turn out from the body (rad, + to the body's right) that puts
## the foot `across` (m, + to the right) of its rest spot, on a surface
## `height` (m) under the leg's top. `side` is +1 for a right leg, -1 left.
static func turn_out(side: float, height: float, across: float) -> float:
	var h := maxf(height, 0.05)
	return atan((side * foot_out(h) + across) / h)


## The longest planted step (half the foot's travel, m) the crawl takes the
## way `dir` (unit, Vector2(across, up the body)): up to `along` (m) along
## the body and `across` (m) across it, an ellipse between.
static func step_cap(dir: Vector2, along: float, across: float) -> float:
	if dir == Vector2.ZERO:
		return along
	var a := dir.x / maxf(across, 0.001)
	var b := dir.y / maxf(along, 0.001)
	return 1.0 / sqrt(a * a + b * b)


## The crawl at `speed` (m/s) the way `dir`: Vector2(strides per second,
## planted step in m). Steps are shorter than walking (RATE) and never past
## `step_cap`; the strides come quicker to match, so a planted foot keeps
## still on the surface while the body passes it. `across` as step_cap's.
static func stride(speed: float, leg_length: float, dir: Vector2, across: float) -> Vector2:
	if speed <= 0.0:
		return Vector2.ZERO
	var natural := DUTY * DragonGait.stride_length(speed, leg_length, 0.0) / RATE * 0.5
	var step := minf(natural, step_cap(dir, REACH * leg_length, across))
	return Vector2(speed * DUTY / (2.0 * maxf(step, 0.001)), step)


## A planted (t < duty) or swinging foot's offset from its rest spot over
## the surface, in metres, Vector2(across, toward the head): it slides back
## against the way the body moves while planted, and reaches ahead again in
## the swing. `dir` is the motion's direction (unit or zero), `step` the half
## length of a planted foot's travel.
static func foot_offset(dir: Vector2, step: float, t: float, duty := DUTY) -> Vector2:
	if dir == Vector2.ZERO or step <= 0.0:
		return Vector2.ZERO
	var along := 0.0
	if t < duty:
		along = 1.0 - 2.0 * t / duty
	else:
		along = -1.0 + 2.0 * smoothstep(0.0, 1.0, (t - duty) / (1.0 - duty))
	return dir * step * along


## How high a lifted foot is off the surface, 0..1 of LIFT (0 planted).
static func lift(t: float, duty := DUTY) -> float:
	if t < duty:
		return 0.0
	return sin((t - duty) / (1.0 - duty) * PI)


## The height (skeleton space, the leg's plane) to aim the ankle at so that,
## once the leg is turned out by `sprawl`, it reaches the surface: `top` is
## the leg's top, `ankle` its rest height over the ground, `raise` how much
## nearer the body the surface is than the ground it stands on.
static func ankle_height(top: float, ankle: float, raise: float, sprawl: float) -> float:
	var drop := top - (ankle + raise)
	return top - drop / maxf(cos(sprawl), 0.2)


## How much nearer the body's pivot the surface is than standing ground
## (m): the ground is a leg's length under it, the surface `reach` (m) off.
static func raise_of(leg_length: float, reach: float) -> float:
	return maxf(leg_length - reach, 0.0)


## How far (m) to draw the body nearer the surface than its pivot's place,
## `reach` (m) off it, for a body this thick.
static func hug(reach: float, body_radius: float) -> float:
	return maxf(reach - body_radius - BELLY_GAP, 0.0)


## World down in body space for a body pitched `pitch` about +X.
static func gravity_in_body(pitch: float) -> Vector3:
	return Vector3(0.0, -cos(pitch), sin(pitch))


## The angle (rad, + away from the surface) the tail hangs at, against the
## line straight back along the body, under a body pitched `pitch`: along
## the surface on a wall, hanging off it under a roof, never into it.
static func tail_hang(pitch: float) -> float:
	return tail_hang_of(gravity_in_body(pitch))


## As `tail_hang`, for world down `g` in body space. The tail lies back
## along the surface whichever way gravity pulls along it (its part toward
## the head too: a dragon heading down a wall must not fold its tail up over
## its back), and only lifts off the surface as far as gravity pulls it
## away (under a roof).
static func tail_hang_of(g: Vector3) -> float:
	return maxf(atan2(g.y, absf(g.z)), TAIL_CLEAR)


## How far (rad, + toward the body's right) the tail curls sideways along
## the surface toward the ground, for world down `g` in body space: none
## heading straight up or down, most heading across (at most TAIL_SIDE).
static func tail_side_of(g: Vector3) -> float:
	var along := Vector2(g.x, g.z)
	if along.length() < 0.05:
		return 0.0
	return clampf(atan2(g.x, absf(g.z)), -TAIL_SIDE, TAIL_SIDE) * along.length()


## Each tail bone's extra pitch (about +X; + bends a tail pointing back
## down) so the tail, drooping at `rest` (each segment's angle below the
## line straight back, as DragonRig lays it out), hangs at `hang` instead,
## by `amount` (0..1).
static func tail_pitches(rest: Array, hang: float, amount: float) -> Array[float]:
	var out: Array[float] = []
	var k := amount * TAIL_HANG
	for i in rest.size():
		# Bone i turns segment i and those after it: the first sets the whole
		# tail's angle, the others undo the bend at their joint.
		var before := -hang if i == 0 else float(rest[i - 1])
		out.append((before - float(rest[i])) * k)
	return out


## The side-to-side bend of the spine at `stride` (rad, + turns the chest
## left), by `amount`: the chest swings away from the fore foot that
## reaches ahead.
static func wave(stride: float, amount: float) -> float:
	return WAVE * sin(TAU * stride) * amount
