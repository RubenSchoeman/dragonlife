class_name StormState
extends RefCounted
## The storm (at most one): a few numbers from which every machine works out
## where it is, how strong it is at a point, its clouds (StormClouds) and its
## wind (StormWind), with the shared clock. Plain, unit-tested. The server
## decides it (StormService), sends it with the time sync and saves it.
## See docs/design/storms.md.

signal changed

## The storm kind (null: no storm).
var def: StormDef
## Its middle (x, z) at `start`.
var origin := Vector2.ZERO
## The way it travels (rad, Vector2.from_angle in x, z).
var angle := 0.0
var speed := 16.0
## Clock seconds it began, and how long it lasts.
var start := 0.0
var life := 0.0
var length := 7000.0
var width := 12000.0
var storm_seed := 0
## Seconds it builds up over (the def's, or shorter from `storm here`).
var grow := 60.0
## Clock seconds the last storm ended (-INF: none yet).
var last_end := -INF
## The world ratio `storm_wind` (Session copies it from the settings; not
## saved here, the settings are).
var wind_ratio := 1.0
## The storm before this one, for the rain it left (not saved or sent).
var _past: StormState


func active() -> bool:
	return def != null


## Whether a storm is on at clock `t`.
func is_on(t: float) -> bool:
	return def != null and t >= start and t <= start + life


## The wind (m/s) at world point `p` at clock `t` (StormWind, with the
## world ratio).
func wind_at(p: Vector3, t: float) -> Vector3:
	return StormWind.at(self, p, t, wind_ratio)


func end_time() -> float:
	return start + life


func direction() -> Vector2:
	return Vector2.from_angle(angle)


## Its middle (x, z) at clock `t`.
func centre_at(t: float) -> Vector2:
	return origin + direction() * speed * (t - start)


## World point (x, z) in storm space at clock `t`: x along the travel
## (front positive), y across.
func to_local(p: Vector2, t: float) -> Vector2:
	var d := p - centre_at(t)
	var dir := direction()
	return Vector2(d.dot(dir), d.dot(Vector2(-dir.y, dir.x)))


## Storm-space point (x along, y height, z across) in the world at clock `t`.
func to_world(local: Vector3, t: float) -> Vector3:
	var c := centre_at(t)
	var dir := direction()
	var flat := dir * local.x + Vector2(-dir.y, dir.x) * local.z
	return Vector3(c.x + flat.x, local.y, c.y + flat.y)


## Strength 0..1 of the footprint at storm-space point `local` (x along,
## y across): full inside, fading out over the def's edge at the rim.
func footprint(local: Vector2) -> float:
	var e := def.edge if def != null else 1500.0
	var da := maxf(absf(local.x) - (length * 0.5 - e), 0.0)
	var dc := maxf(absf(local.y) - (width * 0.5 - e), 0.0)
	var d := pow(pow(da, 4.0) + pow(dc, 4.0), 0.25)
	return 1.0 - smoothstep(0.0, e, d)


## How built up it is at clock `t` (0..1): grows at the start, dies away
## over the def's fade at the end.
func ramp(t: float) -> float:
	if not is_on(t):
		return 0.0
	var fade := def.fade_seconds
	return smoothstep(start, start + maxf(grow, 0.01), t) * (1.0 - smoothstep(end_time() - fade, end_time(), t))


## Strength 0..1 at world point (x, z) at clock `t`.
func strength_at(p: Vector2, t: float) -> float:
	if not is_on(t):
		return 0.0
	return footprint(to_local(p, t)) * ramp(t)


## Distance (m, x z) from world point `p` to the storm's footprint at clock
## `t` (0 inside), for the console and tests.
func distance_to(p: Vector2, t: float) -> float:
	var l := to_local(p, t)
	var da := maxf(absf(l.x) - length * 0.5, 0.0)
	var dc := maxf(absf(l.y) - width * 0.5, 0.0)
	return Vector2(da, dc).length()


## How hard its rain falls, or the last storm's fell, at world point (x, z)
## at clock `t` (now or past), 0..1.
func rain_at(p: Vector2, t: float) -> float:
	var here := strength_at(p, t) * def.rain if def != null else 0.0
	return maxf(here, _past.rain_at(p, t)) if _past != null else here


## Whether there is or was a storm this machine knows of.
func has_rained() -> bool:
	return def != null or _past != null


## Keeps the storm that is about to be forgotten or replaced.
func _remember() -> void:
	if def == null:
		return
	var old := StormState.new()
	for key: String in ["def", "origin", "angle", "speed", "start", "life", "length", "width", "grow"]:
		old.set(key, get(key))
	_past = old


## Starts a storm of `p_def` from clock `now`: its middle the def's spawn
## distance from `near` on a random bearing, heading toward `near` turned
## by up to the def's aim spread; it lasts until it has gone as far again
## beyond `near`.
func begin_near(p_def: StormDef, near: Vector2, now: float, rng: RandomNumberGenerator) -> void:
	var bearing := rng.randf() * TAU
	var mid := near + Vector2.from_angle(bearing) * p_def.spawn_distance
	var heading := (near - mid).angle() + rng.randf_range(-p_def.aim_spread, p_def.aim_spread)
	_begin(p_def, mid, heading, now, 2.0 * p_def.spawn_distance / maxf(p_def.speed, 0.1), p_def.grow_seconds, rng)


## Starts a storm of `p_def` from clock `now` with its middle at `at`,
## heading a random way, growing in over `grow_s` seconds; it lasts until
## its middle has gone the spawn distance.
func begin_at(p_def: StormDef, at: Vector2, now: float, rng: RandomNumberGenerator, grow_s: float = 30.0) -> void:
	_begin(p_def, at, rng.randf() * TAU, now, p_def.spawn_distance / maxf(p_def.speed, 0.1), grow_s, rng)


func _begin(p_def: StormDef, mid: Vector2, heading: float, now: float, p_life: float, grow_s: float, rng: RandomNumberGenerator) -> void:
	_remember()
	def = p_def
	origin = mid
	angle = wrapf(heading, -PI, PI)
	speed = p_def.speed
	start = now
	life = maxf(p_life, grow_s + p_def.fade_seconds)
	length = p_def.length
	width = p_def.width
	storm_seed = rng.randi()
	grow = grow_s
	changed.emit()


## Makes it end from clock `now`, dying away over the def's fade.
func stop(now: float) -> void:
	if not is_on(now):
		return
	life = minf(life, maxf(now - start, 0.0) + def.fade_seconds)
	changed.emit()


## Forgets a storm that is over (server); remembers when it ended.
func clear() -> void:
	if def == null:
		return
	last_end = end_time()
	_remember()
	def = null
	changed.emit()


func to_dict() -> Dictionary:
	var d := {}
	if last_end != -INF:
		d["last_end"] = last_end
	if def == null:
		return d
	d.merge({"id": String(def.id), "origin": [origin.x, origin.y], "angle": angle, "speed": speed, "start": start,
			"life": life, "length": length, "width": width, "seed": storm_seed, "grow": grow})
	return d


func from_dict(d: Dictionary) -> void:
	last_end = float(d.get("last_end", -INF))
	var id := StringName(str(d.get("id", "")))
	var p_def := ContentRegistry.get_def("storms", id) as StormDef if id != &"" else null
	if p_def == null or float(d.get("start", 0.0)) != start:
		_remember()
	def = p_def
	if def != null:
		var o: Variant = d.get("origin", [0.0, 0.0])
		origin = Vector2(float(o[0]), float(o[1])) if o is Array and (o as Array).size() >= 2 else Vector2.ZERO
		angle = float(d.get("angle", 0.0))
		speed = float(d.get("speed", def.speed))
		start = float(d.get("start", 0.0))
		life = float(d.get("life", 0.0))
		length = float(d.get("length", def.length))
		width = float(d.get("width", def.width))
		storm_seed = int(d.get("seed", 0))
		grow = float(d.get("grow", def.grow_seconds))
	changed.emit()


func describe(at: Vector2, t: float) -> String:
	if not is_on(t):
		return "No storm"
	var c := centre_at(t)
	var to := c - at
	return "%s: middle %.0f %.0f, heading %.0f°, %.0f m/s, %.0f × %.0f km; %.1f km away (bearing %.0f°), strength here %.2f, %.0f s left" % [
			def.display_name, c.x, c.y, rad_to_deg(angle), speed, length / 1000.0, width / 1000.0,
			distance_to(at, t) / 1000.0, rad_to_deg(to.angle()), strength_at(at, t), end_time() - t]
