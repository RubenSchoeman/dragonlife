class_name StatusEffects
extends RefCounted
## What an ability hit leaves on an animal or a dragon for a while: burning
## (damage per second), slowed (speed factor) and pushed (a velocity that
## fades out). Plain rules: the server keeps one per animal (Creature) and
## per dragon (Dragon); movement reads `speed_factor()` and `knock`, and the
## server takes `step()`'s burn damage. See docs/design/abilities.md.

const BURNING := 1
const SLOWED := 2

## Burning: damage per second, seconds left, and who set it alight (a
## dragon's net id as a negative number, as FaunaSim's killers).
var burn_dps := 0.0
var burn_left := 0.0
var burn_source := 0
## Slowed: speed × `slow_factor` for `slow_left` seconds.
var slow_factor := 1.0
var slow_left := 0.0
## Pushed: velocity (m/s) added to the body's own, fading to zero over
## `knock_seconds` (`knock_left` of them left).
var knock := Vector3.ZERO
var knock_left := 0.0
var knock_seconds := 0.0
## Where the last hit came from (an animal hit runs away from here).
var hit_from := Vector3.INF


## Applies one hit of `ability`'s effect. `dir`: unit direction from the
## mouth to the target (push goes that way); `source`: as `burn_source`;
## `power`: times the burn damage (the `damage_dealt` ratio).
func apply(ability: AbilityDef, from: Vector3, dir: Vector3, source: int = 0, power: float = 1.0) -> void:
	hit_from = from
	match ability.effect:
		&"burn":
			ignite(ability.effect_strength * power, ability.effect_seconds, source, from)
		&"slow":
			slow_factor = minf(slow_factor if slow_left > 0.0 else 1.0, clampf(ability.effect_strength, 0.0, 1.0))
			slow_left = maxf(slow_left, ability.effect_seconds)
		&"push":
			var flat := Vector3(dir.x, maxf(dir.y, 0.0) * 0.5, dir.z)
			if flat.length_squared() < 0.0001:
				flat = Vector3.UP
			knock = flat.normalized() * ability.effect_strength
			knock_seconds = maxf(ability.effect_seconds, 0.05)
			knock_left = knock_seconds


## Slows it to `factor` for at least `seconds` (the stronger of this and a
## slow already on it), e.g. standing in frost.
func slow(factor: float, seconds: float) -> void:
	slow_factor = minf(slow_factor if slow_left > 0.0 else 1.0, clampf(factor, 0.0, 1.0))
	slow_left = maxf(slow_left, seconds)


## Sets it burning at `dps` for at least `seconds` (the hotter of this and a
## burn already on it), e.g. walking through a wildfire.
func ignite(dps: float, seconds: float, source: int = 0, from: Vector3 = Vector3.INF) -> void:
	if from != Vector3.INF:
		hit_from = from
	burn_dps = maxf(burn_dps if burn_left > 0.0 else 0.0, dps)
	burn_left = maxf(burn_left, seconds)
	burn_source = source


## Advances the timers by `dt`; returns the burn damage done in that time.
func step(dt: float) -> float:
	var burnt := 0.0
	if burn_left > 0.0:
		burnt = burn_dps * minf(dt, burn_left)
		burn_left = maxf(burn_left - dt, 0.0)
	if slow_left > 0.0:
		slow_left = maxf(slow_left - dt, 0.0)
		if slow_left <= 0.0:
			slow_factor = 1.0
	if knock_left > 0.0:
		knock_left = maxf(knock_left - dt, 0.0)
	return burnt


## Velocity the push adds right now (fades linearly to zero).
func knock_velocity() -> Vector3:
	if knock_left <= 0.0:
		return Vector3.ZERO
	return knock * (knock_left / knock_seconds)


func speed_factor() -> float:
	return slow_factor if slow_left > 0.0 else 1.0


func is_burning() -> bool:
	return burn_left > 0.0


func is_slowed() -> bool:
	return slow_left > 0.0


## BURNING | SLOWED, for drawing a tint.
func flags() -> int:
	return (BURNING if is_burning() else 0) | (SLOWED if is_slowed() else 0)


func clear() -> void:
	burn_left = 0.0
	slow_left = 0.0
	slow_factor = 1.0
	knock_left = 0.0
	hit_from = Vector3.INF


func describe() -> String:
	var parts := PackedStringArray()
	if is_burning():
		parts.append("burning %.0f/s %.1f s" % [burn_dps, burn_left])
	if is_slowed():
		parts.append("slowed x%.2f %.1f s" % [slow_factor, slow_left])
	if knock_left > 0.0:
		parts.append("pushed %.1f m/s" % knock_velocity().length())
	return ", ".join(parts)
