class_name AbilityRules
extends RefCounted
## Where an ability comes from and goes, and what it costs. Plain rules;
## AbilityService applies them on the server (and replays projectiles on
## clients for the picture). See docs/design/abilities.md.

## The head looks at most this far to the side / up or down from the body
## (rad); the breath goes where the head points (as DragonAnimator).
const AIM_YAW_MAX := 1.3
const AIM_PITCH_MAX := 0.9
## A breath needs at least this much in the bar; when it runs below, the
## breath stops until the key is let go (the trickle back does not keep a
## held breath sputtering).
const BREATH_MIN := 0.5
## A cooked corpse is worth this much more food.
const COOK_BONUS := 1.5
## A shot hits a body it passes within this distance (m) of, besides the
## rock's own size.
const SHOT_SLACK := 0.3


## Where the breath leaves the mouth: the head, raised at the end of the neck
## in front of the chest, turned toward the look direction.
static func mouth(def: DragonDef, pos: Vector3, yaw: float) -> Vector3:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return pos + forward * (def.body_length * 0.5 + def.neck_length * 0.6 + def.head_length * 0.8) \
			+ Vector3.UP * (def.leg_length + def.neck_length * 0.6)


## Unit direction the breath (or a shot) goes: the look direction, limited
## to what the head can turn to from the body heading `yaw`.
static func aim(yaw: float, look_yaw: float, look_pitch: float) -> Vector3:
	var rel := clampf(angle_difference(yaw, look_yaw), -AIM_YAW_MAX, AIM_YAW_MAX)
	var pitch := clampf(look_pitch, -AIM_PITCH_MAX, AIM_PITCH_MAX)
	var y := yaw + rel
	return Vector3(-sin(y) * cos(pitch), sin(pitch), -cos(y) * cos(pitch))


## Energy a held breath uses in `dt` seconds (times the `ability_cost` ratio).
static func breath_cost(ability: AbilityDef, dt: float, ratio: float) -> float:
	return ability.energy_per_second * dt * ratio


## Whether `energy` pays for one shot (times the `ability_cost` ratio).
static func can_shoot(ability: AbilityDef, energy: float, ratio: float) -> bool:
	return energy >= ability.energy_per_use * ratio


## True when `target` (a body of `target_radius`) is inside the breath cone
## from `origin` along unit `dir`.
static func in_cone(ability: AbilityDef, origin: Vector3, dir: Vector3, target: Vector3, target_radius: float = 0.0) -> bool:
	var to := target - origin
	var dist := to.length()
	if dist - target_radius > ability.reach:
		return false
	if dist <= target_radius:
		return true
	var along := to.dot(dir)
	if along <= 0.0:
		return false
	# Angle to the axis, widened by the body's size at that distance.
	var angle := acos(clampf(along / dist, -1.0, 1.0))
	return angle - atan2(target_radius, dist) <= ability.cone_angle


## The pitch (rad) to shoot at for the low arc that comes down on a point
## `to` away from the mouth (an NPC's aim, an archer's): the exact ballistic
## low angle; out of reach, the farthest shot's (45° over the line to it).
static func lob_pitch(ability: AbilityDef, to: Vector3) -> float:
	var flat := maxf(Vector2(to.x, to.z).length(), 0.01)
	var straight := atan2(to.y, flat)
	var g := ability.gravity
	var v2 := ability.speed * ability.speed
	if g <= 0.0:
		return straight
	var root := v2 * v2 - g * (g * flat * flat + 2.0 * to.y * v2)
	if root < 0.0:
		return straight + PI / 4.0
	return atan((v2 - sqrt(root)) / (g * flat))


## The launch velocity of the low arc from `from` that comes down on `to`
## (the 45° shot, the farthest, when `to` is out of reach).
static func lob_velocity(ability: AbilityDef, from: Vector3, to: Vector3) -> Vector3:
	var pitch := lob_pitch(ability, to - from)
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	flat = flat.normalized() if flat.length_squared() > 1e-6 else Vector3.FORWARD
	return (flat * cos(pitch) + Vector3.UP * sin(pitch)) * ability.speed


## A shot's launch velocity: the aim direction at the ability's speed, plus
## the dragon's own velocity.
static func launch_velocity(ability: AbilityDef, dir: Vector3, carrier_velocity: Vector3) -> Vector3:
	return dir * ability.speed + carrier_velocity


## One step of a shot's flight: [new position, new velocity].
static func projectile_step(ability: AbilityDef, pos: Vector3, vel: Vector3, dt: float) -> Array[Vector3]:
	var v := vel + Vector3.DOWN * ability.gravity * dt
	return [pos + (vel + v) * 0.5 * dt, v]


## Where a shot crosses into the ground between `from` and `to`, found by
## halving the step. `sdf`: terrain value at a point (negative = solid).
static func landing_point(from: Vector3, to: Vector3, sdf: Callable, iterations: int = 6) -> Vector3:
	var a := from
	var b := to
	for i in iterations:
		var m := (a + b) * 0.5
		if float(sdf.call(m)) < 0.0:
			b = m
		else:
			a = m
	return (a + b) * 0.5


## Whether a shot coming down on the ground knocks a crater: only a
## dragon's, and only if its ability has one. Every crater is a saved
## terrain edit; castles shooting all day would fill the save.
static func makes_crater(ability: AbilityDef, by_dragon: bool) -> bool:
	return by_dragon and ability.crater_radius > 0.0


## The peers to tell about a shot at `at`: every one for a dragon's shot,
## else those whose dragon is within `range` m. `peers`: peer -> position.
static func shot_peers(at: Vector3, peers: Dictionary, by_dragon: bool, range: float) -> Array[int]:
	var out: Array[int] = []
	for peer: int in peers:
		if by_dragon or (peers[peer] as Vector3).distance_squared_to(at) <= range * range:
			out.append(peer)
	return out


## Server ticks a rapid ability's shot may come early by (a client's
## repeats arrive unevenly); the next is that much later, so the rate holds.
const RAPID_SLACK := 3


## Whether the dragon's own machine asks for a shot this tick: on the press,
## and for a rapid ability every `cooldown` after it while the key is held.
## `ticks_held`: physics ticks since the press (0 on the press).
static func shot_due(ability: AbilityDef, ticks_held: int, tick_rate: int) -> bool:
	if ticks_held == 0:
		return true
	return ability.rapid and ticks_held % cooldown_ticks(ability, tick_rate) == 0


## Whether the server lets a shot go at `tick` when the last one set
## `ready_tick` (a rapid one may be RAPID_SLACK early).
static func shot_ready(ability: AbilityDef, tick: int, ready_tick: int) -> bool:
	return tick >= ready_tick - (RAPID_SLACK if ability.rapid else 0)


## The tick the next shot is due after one at `tick`: an early shot does
## not bring the one after it forward.
static func next_ready(ability: AbilityDef, tick: int, ready_tick: int, tick_rate: int) -> int:
	return maxi(tick, ready_tick) + cooldown_ticks(ability, tick_rate)


## The aim of shot number `shot` of an ability with `spread`: `dir` turned
## by up to that angle, the same for the same number (no random state).
static func spread_dir(ability: AbilityDef, dir: Vector3, shot: int) -> Vector3:
	if ability.spread <= 0.0:
		return dir
	var a := sin(shot * 12.9898) * 43758.5453
	var b := sin(shot * 78.233 + 1.7) * 24634.6345
	var turn := (a - floorf(a)) * TAU
	var off := sqrt(b - floorf(b)) * ability.spread
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT).normalized()
	var up := side.cross(dir)
	return (dir * cos(off) + (side * cos(turn) + up * sin(turn)) * sin(off)).normalized()


## Seconds between shots, in physics ticks.
static func cooldown_ticks(ability: AbilityDef, tick_rate: int) -> int:
	return maxi(roundi(ability.cooldown * tick_rate), 1)


## Damage a breath does to one target in `dt` seconds (times the
## `damage_dealt` ratio).
static func breath_damage(ability: AbilityDef, dt: float, ratio: float) -> float:
	return ability.damage_per_second * dt * ratio


## True when a shot at `at` touches a body at `target` of `target_radius`.
static func shot_hits(ability: AbilityDef, at: Vector3, target: Vector3, target_radius: float) -> bool:
	return at.distance_to(target) <= target_radius + ability.particle_size + SHOT_SLACK


## True when a body at `target` of `target_radius` is inside the splash of
## a shot coming down at `at`. `touched`: it stopped on a body (not the
## ground), so the reach is at least the touch's (an arrow, no splash,
## still hurts what it touched).
static func in_splash(ability: AbilityDef, at: Vector3, target: Vector3, target_radius: float, touched: bool = false) -> bool:
	return at.distance_to(target) - target_radius <= splash_reach(ability, touched)


## How far (m) past a body's radius a shot's splash reaches.
static func splash_reach(ability: AbilityDef, touched: bool) -> float:
	return maxf(ability.splash_radius, ability.particle_size + SHOT_SLACK) if touched else ability.splash_radius


## Cooks a corpse: +50 % food, once. Returns true if it was raw.
static func cook(item: FoodItem) -> bool:
	if item.cooked:
		return false
	item.cooked = true
	item.portions *= COOK_BONUS
	if item.shown == 0:
		item.shown = 1
	item.version += 1
	return true


## Freezes a corpse until `now + seconds` (world time): its rot is put off
## by as long as the frozen time grows. Returns true if it was not frozen.
static func freeze(item: FoodItem, now: float, seconds: float) -> bool:
	var was := item.is_frozen(now)
	var until := now + seconds
	var extra := until - maxf(item.frozen_until, now)
	if extra <= 0.0:
		return false
	if item.rot_at > 0.0:
		item.rot_at += extra
	item.frozen_until = until
	var look := item.look(now)
	if look != item.shown:
		item.shown = look
		item.version += 1
	return not was


## Digging power while the ability key is held during digging: the
## ability's `dig_boost` when it has one and the bar has something in it,
## else 1.
static func dig_boost(ability: AbilityDef, holding: bool, energy: float) -> float:
	if ability == null or ability.dig_boost <= 1.0 or not holding or energy < BREATH_MIN:
		return 1.0
	return ability.dig_boost


## Energy one boosted dig bite costs: the ability's per-second cost for the
## time between bites (`bites_per_second` already boosted), times `ratio`.
static func dig_boost_cost(ability: AbilityDef, bites_per_second: float, ratio: float) -> float:
	return ability.energy_per_second / maxf(bites_per_second, 0.01) * ratio
