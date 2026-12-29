class_name CombatRules
extends RefCounted
## What a dragon's bite and claw reach, and what it can carry. Plain rules;
## CombatService applies them on the server. See docs/design/fauna.md,
## "Bite, grab, carry, cling" and "Claw strike".

## The server's copies of remote dragons and animals lag a little; reach
## gets this much slack (m) for them.
## Aim gaps (rad) closer than this count as a tie (CombatRules.aim_better).
const AIM_TIE := 0.0001
const REMOTE_SLACK := 2.0


## Middle of an animal's body (what a bite or claw aims at).
static func centre(c: Creature) -> Vector3:
	if c.is_fish():
		return c.position
	return c.position + Vector3.UP * c.def.height * 0.5 * c.scale


## Rough radius of an animal's body (m).
static func radius(c: Creature) -> float:
	return c.def.length * 0.4 * c.scale


## Middle of a dragon's torso: what bites, claws, breath and shots hit.
## `def` is its grown def, `pos` where it stands.
static func dragon_centre(def: DragonDef, pos: Vector3) -> Vector3:
	return pos + Vector3.UP * (def.leg_length + def.body_radius)


## Radius (m) of the ball a dragon is hit as: half its torso length.
static func dragon_radius(def: DragonDef) -> float:
	return def.body_length * 0.5


## Where a dragon's teeth are when it bites at another dragon: the lowered
## mouth (`mouth`, as for eating), raised toward the target as far as the
## neck lifts the head (to half the neck's length over the back). `pos`:
## where the biter stands.
static func bite_point(def: DragonDef, pos: Vector3, mouth: Vector3, target: Vector3) -> Vector3:
	var top := pos.y + def.leg_length + def.body_radius * 2.0 + def.neck_length * 0.5
	return Vector3(mouth.x, clampf(target.y, minf(mouth.y, top), top), mouth.z)


## The ray through the player's aim dot (the screen centre), from the point
## the dragon camera orbits: the camera sits on this line behind it, so
## whatever the dot shows lies along it. `pos`: the dragon's origin; `size`:
## Dragon.size(); look yaw and pitch as DragonInput's (pitch 0 = the camera
## at rest). Returns [origin, unit direction]. `eye` (first person, from
## AimRules.eye): the view starts there instead and is level at pitch 0, as
## DragonCamera's first-person view.
static func aim_ray(pos: Vector3, size: float, look_yaw: float, look_pitch: float, eye: Vector3 = Vector3.INF) -> Array[Vector3]:
	if eye.is_finite():
		return [eye, -Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0)).z]
	var view_scale := clampf(size, 0.2, 1.0)
	var origin := pos + Vector3.UP * DragonCamera.DRAGON_HEIGHT * view_scale
	var dir := -Basis.from_euler(Vector3(look_pitch + DragonCamera.REST_PITCH, look_yaw, 0.0)).z
	return [origin, dir]


## How far a body (centre, radius) is from the aim ray (aim_ray) by angle
## (rad), its own size taken off: 0 when the dot is on it. Bodies behind
## the ray's origin are measured from the origin.
static func aim_gap(ray: Array[Vector3], centre: Vector3, target_radius: float) -> float:
	var to := centre - ray[0]
	var dist := to.length()
	if dist < 0.001:
		return 0.0
	var angle := ray[1].angle_to(to)
	return maxf(angle - asin(clampf(target_radius / dist, 0.0, 1.0)), 0.0)


## Whether a target at aim gap `gap` (aim_gap) with `radius` beats the best
## so far: the nearer the aim dot wins; on a tie (the dot on both, gap 0)
## the smaller one, so a loose part lying against a body is the one taken.
static func aim_better(gap: float, radius: float, best_gap: float, best_radius: float) -> bool:
	if absf(gap - best_gap) > AIM_TIE:
		return gap < best_gap
	return radius < best_radius


## Whether a dragon can hurt another at all. `family`: one of them is an
## NPC dragon that counts the other, a player's dragon of its species, as
## its own (a mother and her young: neither hurts the other), or both are
## players sharing a nest (a pair); `pvp`: the world's ratio on damage
## between players.
static func can_hurt(attacker_is_player: bool, target_is_player: bool, family: bool, pvp: float) -> bool:
	if attacker_is_player and target_is_player:
		return pvp > 0.0 and not family
	return not family


## What damage done to a dragon is multiplied by on the attacker's side:
## players deal `damage_dealt`, and `pvp` on top against another player.
## (The target's `damage_taken` is applied by its vitals.)
static func dealt_ratio(attacker_is_player: bool, target_is_player: bool, ratios: WorldSettings) -> float:
	if not attacker_is_player:
		return 1.0
	return ratios.damage_dealt * (ratios.pvp if target_is_player else 1.0)


## True when a bite from `mouth` reaches a body at `target` of `target_radius`.
static func bite_reaches(def: DragonDef, mouth: Vector3, target: Vector3, target_radius: float, slack: float = 0.0) -> bool:
	return mouth.distance_to(target) - target_radius <= def.bite_reach + slack


## True when a claw strike from `chest` (dragon facing `yaw`) hits a body at
## `target`: within reach and inside the arc in front.
static func claw_hits(def: DragonDef, chest: Vector3, yaw: float, target: Vector3, target_radius: float, slack: float = 0.0) -> bool:
	var to := target - chest
	if to.length() - target_radius > def.claw_reach + slack:
		return false
	var flat := Vector2(to.x, to.z)
	if flat.length() < 0.5:
		return true  # right under the chest
	var forward := Vector2(-sin(yaw), -cos(yaw))
	return absf(forward.angle_to(flat)) <= def.claw_arc


## True when a tail sweep from the hips hits a body at `target`
## (TailRules.hits: behind and beside, within the tail's reach).
static func tail_hits(def: DragonDef, hips: Vector3, yaw: float, target: Vector3, target_radius: float, slack: float = 0.0) -> bool:
	return TailRules.hits(def, hips, yaw, target, target_radius, slack)


static func can_carry(def: DragonDef, mass: float) -> bool:
	return mass <= def.carry_capacity


## Share of the carrying capacity a load uses (0..1), for DragonMotion.load.
static func load_share(def: DragonDef, mass: float) -> float:
	return clampf(mass / maxf(def.carry_capacity, 1.0), 0.0, 1.0)


## Physics ticks of a cooldown.
static func cooldown_ticks(seconds: float, tick_rate: int) -> int:
	return maxi(roundi(seconds * tick_rate), 1)
