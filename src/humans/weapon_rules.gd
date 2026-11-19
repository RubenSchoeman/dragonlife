class_name WeaponRules
extends RefCounted
## Where a human player's weapons reach and how hard: melee hits, blocks,
## shots. Plain static rules. See docs/design/human_player.md ("Part C").

## A bow loosed at a share `s` of its full draw flies and hurts × this.
static func draw_power(share: float) -> float:
	return 0.5 + 0.5 * clampf(share, 0.0, 1.0)


## Whether a melee blow of `weapon` from `chest`, facing `yaw`, reaches a
## body centred at `target` of `radius` (`slack`: extra reach for a body
## seen late over the network).
static func melee_hits(weapon: WeaponDef, chest: Vector3, yaw: float, target: Vector3, radius: float, slack: float = 0.0) -> bool:
	var to := target - chest
	if to.length() - radius > weapon.reach + slack:
		return false
	var flat := Vector2(to.x, to.z)
	if flat.length() < 0.3:
		return true
	var forward := Vector2(-sin(yaw), -cos(yaw))
	# A wide body counts when any of it is inside the arc.
	var widen := atan2(radius, flat.length())
	return absf(forward.angle_to(flat)) <= deg_to_rad(weapon.arc) + widen


## What share of a hit gets through: × (1 − block_share) while `blocking`
## with `weapon` and the hit comes from `to_source` (toward where it came
## from) within its `block_arc` of `forward`. INF / zero: from nowhere.
static func block_factor(weapon: WeaponDef, blocking: bool, forward: Vector3, to_source: Vector3) -> float:
	if not blocking or weapon == null or not weapon.can_block() or to_source == Vector3.INF:
		return 1.0
	var flat := Vector3(to_source.x, 0.0, to_source.z)
	var fwd := Vector3(forward.x, 0.0, forward.z)
	if flat.length_squared() < 0.0001 or fwd.length_squared() < 0.0001:
		return 1.0
	if rad_to_deg(fwd.angle_to(flat)) > weapon.block_arc:
		return 1.0
	return 1.0 - weapon.block_share


## The look direction (DragonInput.look_yaw / look_pitch) as a unit vector.
static func aim_direction(look_yaw: float, look_pitch: float) -> Vector3:
	return Vector3(-sin(look_yaw) * cos(look_pitch), sin(look_pitch), -cos(look_yaw) * cos(look_pitch))


## Launch velocity of a shot of `weapon` along the look at `power` (0..1).
static func shot_velocity(weapon: WeaponDef, look_yaw: float, look_pitch: float, power: float) -> Vector3:
	return aim_direction(look_yaw, look_pitch) * weapon.missile_speed * draw_power(power)
