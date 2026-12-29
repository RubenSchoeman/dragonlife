class_name AimRules
extends RefCounted
## Where a player's breath and shots go: from the mouth toward the spot the
## crosshair (the screen centre) shows. The crosshair's ray starts at the
## camera's orbit point (CombatRules.aim_ray), not at the mouth, so the two
## lines meet at one distance only; the shot is aimed from the mouth at the
## point the crosshair's ray meets (the ground or a body), with the drop of
## a heavy shot and the dragon's own speed allowed for. Plain rules;
## AbilityService finds the point. See docs/design/abilities.md, "Aiming".

## The crosshair's ray is followed this far (m); meeting nothing, the shot
## goes toward the point this far along it.
const FAR := 150.0
## Forest trunks stop the crosshair's ray within this (m); past it a tree
## is too far off to aim at by its trunk.
const TRUNK_REACH := 80.0
## A player's head turns at most this far from the body's heading for a
## breath or a shot (as far as the drawn head turns, DragonAnimator).
const YAW_MAX := 1.9
## ... and this far up or down from level (rad): nearly straight down from
## the air at prey below.
const PITCH_MAX := 1.4
## Rounds of allowing for the dragon's own speed (the time in flight
## depends on the aim).
const LEAD_ROUNDS := 3


## The eye of a dragon seen in first person, without its drawn model (the
## server; the camera's stand-in headless): over the mouth, turned with the
## view. `view_yaw`: FirstPersonRules.view_yaw.
static func eye(def: DragonDef, pos: Vector3, view_yaw: float) -> Vector3:
	return AbilityRules.mouth(def, pos, view_yaw) + Vector3.UP * def.body_radius * 0.4


## How far along `ray` ([origin, unit dir]) it first meets a ball (centre,
## radius); INF when it misses or the ball is behind. A ray starting inside
## the ball meets it at 0.
static func ball_hit(ray: Array[Vector3], centre: Vector3, radius: float) -> float:
	var to := centre - ray[0]
	var along := to.dot(ray[1])
	var miss2 := to.length_squared() - along * along
	var r2 := radius * radius
	if miss2 > r2:
		return INF
	var half := sqrt(r2 - miss2)
	if along + half < 0.0:
		return INF
	return maxf(along - half, 0.0)


## How far along `ray` it first meets a standing trunk: an upright cylinder
## of `radius` from `base` up `height` m; INF when it misses, passes over or
## under it, or the trunk is behind. A ray starting inside it meets it at 0.
static func trunk_hit(ray: Array[Vector3], base: Vector3, radius: float, height: float) -> float:
	var o := Vector2(ray[0].x - base.x, ray[0].z - base.z)
	var d := Vector2(ray[1].x, ray[1].z)
	var a := d.length_squared()
	var c := o.length_squared() - radius * radius
	var t := 0.0
	if c > 0.0:
		if a < 1e-8:
			return INF  # straight up or down, outside it
		var b := o.dot(d)
		var disc := b * b - a * c
		if b >= 0.0 or disc < 0.0:
			return INF
		t = (-b - sqrt(disc)) / a
	var y := ray[0].y + ray[1].y * t
	if y < base.y or y > base.y + height:
		return INF
	return t


## How far along `ray` it comes down to the sea's surface (`sea_level`);
## INF when it does not (level, rising, or starting under water: a
## swimming dragon aims through the water).
static func water_hit(ray: Array[Vector3], sea_level: float) -> float:
	if ray[0].y <= sea_level or ray[1].y >= -0.0001:
		return INF
	return (ray[0].y - sea_level) / -ray[1].y


## How far along `ray` (within `far` m) it first goes into the terrain
## whose SDF `sdf` gives (negative = solid); INF when it does not. Marched
## in `step` m steps, then narrowed down. The crosshair's ray uses it past
## the terrain's collision, which is built only near the viewers
## (fix/movement-smoothness: far collision made the game stutter).
static func terrain_hit(ray: Array[Vector3], far: float, sdf: Callable, step := 2.0) -> float:
	var prev := ray[0]
	var d := 0.0
	while d < far:
		d = minf(d + step, far)
		var p := ray[0] + ray[1] * d
		if float(sdf.call(p)) < 0.0:
			return ray[0].distance_to(AbilityRules.landing_point(prev, p, sdf))
		prev = p
	return INF


## The point the crosshair shows: `hit` m along the ray (INF: nothing met,
## FAR along it).
static func point(ray: Array[Vector3], hit: float) -> Vector3:
	return ray[0] + ray[1] * minf(hit, FAR)


## Unit direction from `mouth` toward `target`, held to what the head turns
## to from the body heading `body_yaw`.
static func toward(body_yaw: float, mouth: Vector3, target: Vector3) -> Vector3:
	var to := target - mouth
	if to.length_squared() < 0.0001:
		return Vector3(-sin(body_yaw), 0.0, -cos(body_yaw))
	return held(body_yaw, atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


## The direction of yaw and pitch (rad), held to the head's reach.
static func held(body_yaw: float, yaw: float, pitch: float) -> Vector3:
	var y := body_yaw + clampf(angle_difference(body_yaw, yaw), -YAW_MAX, YAW_MAX)
	var p := clampf(pitch, -PITCH_MAX, PITCH_MAX)
	return Vector3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p))


## The unit direction to shoot from `mouth` to come down on `target`: the
## low arc for a heavy shot (out of reach: the farthest shot toward it),
## aimed off by the dragon's own speed `carrier`, which the shot carries
## along (AbilityRules.launch_velocity adds it). `exact`: the target is a
## spot the crosshair is on (the ground, a body); false (the crosshair on
## the sky), the shot goes straight along the line and drops as it will.
static func shot_direction(ability: AbilityDef, body_yaw: float, mouth: Vector3, target: Vector3, carrier: Vector3, exact: bool = true) -> Vector3:
	var dir := toward(body_yaw, mouth, target)
	if exact:
		var aim_at := target
		for i in LEAD_ROUNDS:
			var to := aim_at - mouth
			var flat := Vector2(to.x, to.z)
			var pitch := arc_pitch(ability, to)
			dir = held(body_yaw, atan2(-to.x, -to.z) if flat.length() > 0.01 else body_yaw, pitch)
			var seconds := flat.length() / maxf(ability.speed * cos(pitch), 0.01) if flat.length() > 0.01 \
					else to.length() / maxf(ability.speed, 0.01)
			aim_at = target - carrier * seconds
	return dir


## The pitch (rad) of the low arc from the mouth to a point `to` away; out of
## reach, the angle that throws farthest toward it (45° plus half the slope).
static func arc_pitch(ability: AbilityDef, to: Vector3) -> float:
	var flat := maxf(Vector2(to.x, to.z).length(), 0.01)
	var straight := atan2(to.y, flat)
	var g := ability.gravity
	if g <= 0.0:
		return straight
	var v2 := ability.speed * ability.speed
	var root := v2 * v2 - g * (g * flat * flat + 2.0 * to.y * v2)
	if root < 0.0:
		return PI / 4.0 + straight * 0.5
	return atan((v2 - sqrt(root)) / (g * flat))
