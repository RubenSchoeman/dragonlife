class_name CombatRules
extends RefCounted
## What a dragon's bite and claw reach, and what it can carry. Plain rules;
## CombatService applies them on the server. See docs/design/fauna.md,
## "Bite, grab, carry, cling" and "Claw strike".

## The server's copies of remote dragons and animals lag a little; reach
## gets this much slack (m) for them.
const REMOTE_SLACK := 2.0


## Middle of an animal's body (what a bite or claw aims at).
static func centre(c: Creature) -> Vector3:
	if c.is_fish():
		return c.position
	return c.position + Vector3.UP * c.def.height * 0.5 * c.scale


## Rough radius of an animal's body (m).
static func radius(c: Creature) -> float:
	return c.def.length * 0.4 * c.scale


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


static func can_carry(def: DragonDef, mass: float) -> bool:
	return mass <= def.carry_capacity


## Share of the carrying capacity a load uses (0..1), for DragonMotion.load.
static func load_share(def: DragonDef, mass: float) -> float:
	return clampf(mass / maxf(def.carry_capacity, 1.0), 0.0, 1.0)


## Physics ticks of a cooldown.
static func cooldown_ticks(seconds: float, tick_rate: int) -> int:
	return maxi(roundi(seconds * tick_rate), 1)
