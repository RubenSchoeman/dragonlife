class_name StatusEffects
extends RefCounted
## What an ability hit leaves on an animal or a dragon for a while: burning
## (damage per second), slowed (speed factor; `slow_cold`: frozen) and
## pushed (a velocity that fades out); a player's body also gets wet
## (WetRules: puts burning out, halves new burns). Plain rules: the server keeps one per animal (Creature) and
## per dragon (Dragon); movement reads `speed_factor()` and `knock`, and the
## server takes `step()`'s burn damage. See docs/design/abilities.md.

const BURNING := 1
const SLOWED := 2
## Knocked down (a wing gust): lies there, does nothing, for a while.
const DOWN := 4
## The flags that tint a body (DOWN changes its pose instead).
const TINT := BURNING | SLOWED
## A new burn on a wet body lasts this share of its time.
const WET_BURN := 0.5

## Burning: damage per second, seconds left, and who set it alight (a
## dragon's net id as a negative number, as FaunaSim's killers).
var burn_dps := 0.0
var burn_left := 0.0
var burn_source := 0
## Slowed: speed × `slow_factor` for `slow_left` seconds.
var slow_factor := 1.0
var slow_left := 0.0
## The slow is from something cold (AbilityDef/PatchDef.chills): frozen.
var slow_cold := false
## Wet: seconds until dry (players' bodies only, WetRules).
var wet_left := 0.0
## Pushed: velocity (m/s) added to the body's own, fading to zero over
## `knock_seconds` (`knock_left` of them left).
var knock := Vector3.ZERO
var knock_left := 0.0
## Knocked down: seconds left lying there (docs/design/wing_gust.md).
var down_left := 0.0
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
			slow(ability.effect_strength, ability.effect_seconds, ability.chills)
		&"push":
			var flat := Vector3(dir.x, maxf(dir.y, 0.0) * 0.5, dir.z)
			if flat.length_squared() < 0.0001:
				flat = Vector3.UP
			push(flat, ability.effect_strength, ability.effect_seconds)


## Pushes it along `dir` at `speed` m/s, fading to nothing over `seconds`
## (replaces a push already on it): the water jet, a tail sweep.
func push(dir: Vector3, speed: float, seconds: float) -> void:
	if dir.length_squared() < 0.0001 or speed <= 0.0:
		return
	knock = dir.normalized() * speed
	knock_seconds = maxf(seconds, 0.05)
	knock_left = knock_seconds


## Slows it to `factor` for at least `seconds` (the stronger of this and a
## slow already on it), e.g. standing in frost. `cold`: it freezes (the
## slow stays cold until it ends once anything cold touched it).
func slow(factor: float, seconds: float, cold: bool = false) -> void:
	slow_cold = cold or (slow_cold and slow_left > 0.0)
	slow_factor = minf(slow_factor if slow_left > 0.0 else 1.0, clampf(factor, 0.0, 1.0))
	slow_left = maxf(slow_left, seconds)


## Sets it burning at `dps` for at least `seconds` (the hotter of this and a
## burn already on it), e.g. walking through a wildfire. Wet: half as long.
func ignite(dps: float, seconds: float, source: int = 0, from: Vector3 = Vector3.INF) -> void:
	if from != Vector3.INF:
		hit_from = from
	if is_wet():
		seconds *= WET_BURN
	burn_dps = maxf(burn_dps if burn_left > 0.0 else 0.0, dps)
	burn_left = maxf(burn_left, seconds)
	burn_source = source


## Makes it wet for at least `seconds`: burning goes out.
func soak(seconds: float) -> void:
	wet_left = maxf(wet_left, seconds)
	burn_left = 0.0


## Dries it at once (lava).
func dry() -> void:
	wet_left = 0.0


## Advances the timers by `dt`; returns the burn damage done in that time.
func step(dt: float) -> float:
	var burnt := 0.0
	if wet_left > 0.0:
		wet_left = maxf(wet_left - dt, 0.0)
	if burn_left > 0.0:
		burnt = burn_dps * minf(dt, burn_left)
		burn_left = maxf(burn_left - dt, 0.0)
	if slow_left > 0.0:
		slow_left = maxf(slow_left - dt, 0.0)
		if slow_left <= 0.0:
			slow_factor = 1.0
			slow_cold = false
	if knock_left > 0.0:
		knock_left = maxf(knock_left - dt, 0.0)
	if down_left > 0.0:
		down_left = maxf(down_left - dt, 0.0)
	return burnt


## Velocity the push adds right now (fades linearly to zero).
func knock_velocity() -> Vector3:
	if knock_left <= 0.0:
		return Vector3.ZERO
	return knock * (knock_left / knock_seconds)


## Knocks it down for at least `seconds` (the longer of this and one on it).
func knock_down(seconds: float) -> void:
	down_left = maxf(down_left, seconds)


func is_down() -> bool:
	return down_left > 0.0


func speed_factor() -> float:
	return slow_factor if slow_left > 0.0 else 1.0


func is_burning() -> bool:
	return burn_left > 0.0


func is_slowed() -> bool:
	return slow_left > 0.0


## Slowed by something cold.
func is_frozen() -> bool:
	return slow_left > 0.0 and slow_cold


func is_wet() -> bool:
	return wet_left > 0.0


## BURNING | SLOWED (a tint) | DOWN (a pose), for drawing.
func flags() -> int:
	return (BURNING if is_burning() else 0) | (SLOWED if is_slowed() else 0) | (DOWN if is_down() else 0)


func clear() -> void:
	burn_left = 0.0
	slow_left = 0.0
	slow_factor = 1.0
	slow_cold = false
	wet_left = 0.0
	knock_left = 0.0
	down_left = 0.0
	hit_from = Vector3.INF


func describe() -> String:
	var parts := PackedStringArray()
	if is_burning():
		parts.append("burning %.0f/s %.1f s" % [burn_dps, burn_left])
	if is_slowed():
		parts.append("%s x%.2f %.1f s" % ["frozen" if slow_cold else "slowed", slow_factor, slow_left])
	if is_wet():
		parts.append("wet %.1f s" % wet_left)
	if knock_left > 0.0:
		parts.append("pushed %.1f m/s" % knock_velocity().length())
	if is_down():
		parts.append("knocked down %.1f s" % down_left)
	return ", ".join(parts)
