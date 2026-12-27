class_name WeatherState
extends RefCounted
## The weather, from the seed and the world clock (plain, unit-tested). On
## its own it runs in spells of SPELL_HOURS, each spell's WeatherDef picked
## by weight from the seed, blending into the next over BLEND_HOURS: every
## peer works out the same weather with nothing sent. The console can set
## it (an override, for some hours or until `weather auto`); the server
## sends the override to clients and saves it. See docs/design/clouds.md,
## "Weather".

signal changed

const SPELL_HOURS := 8.0
const BLEND_HOURS := 1.0

var world_seed := 1
var day_length := WorldClock.DEFAULT_DAY_LENGTH
## Set from the console: the weather id, when it was set and until when
## (clock seconds; INF until `weather auto`), how long it blends in, and the
## weather it blends from.
var override_id: StringName = &""
var override_from := 0.0
var override_until := INF
var override_blend := 0.0
var _override_start := WeatherMix.new()
var _defs: Array[WeatherDef] = []
var _by_id := {}
var _total := 0.0


func _init(p_seed: int = 1, defs: Array = [], p_day_length: float = WorldClock.DEFAULT_DAY_LENGTH) -> void:
	world_seed = p_seed
	day_length = p_day_length
	for d: WeatherDef in defs:
		_defs.append(d)
		_by_id[d.id] = d
		_total += maxf(d.weight, 0.0)


func defs() -> Array[WeatherDef]:
	return _defs


func get_def(id: StringName) -> WeatherDef:
	return _by_id.get(id)


func hours(h: float) -> float:
	return h / 24.0 * day_length


## The weather of auto spell `index` (from the seed).
func spell_def(index: int) -> WeatherDef:
	if _defs.is_empty():
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(index, world_seed * 7 + 3))
	var pick := rng.randf() * _total
	for d in _defs:
		if d.weight <= 0.0:
			continue
		pick -= d.weight
		if pick < 0.0:
			return d
	return _defs[-1]


func spell_index(seconds: float) -> int:
	return floori(seconds / hours(SPELL_HOURS))


## The weather on its own (no override) at clock `seconds`.
func auto_mix(seconds: float) -> WeatherMix:
	var spell_len := hours(SPELL_HOURS)
	var i := spell_index(seconds)
	var here := WeatherMix.of(spell_def(i))
	var into := fposmod(seconds, spell_len)
	var blend := hours(BLEND_HOURS)
	if into > spell_len - blend:
		var next := spell_def(i + 1)
		if next != spell_def(i):
			return here.lerp(WeatherMix.of(next), smoothstep(spell_len - blend, spell_len, into))
	return here


## The weather at clock `seconds`, with the override.
func mix_at(seconds: float) -> WeatherMix:
	if override_id == &"" or seconds < override_from:
		return auto_mix(seconds)
	var target := WeatherMix.of(get_def(override_id))
	var m := target
	if override_blend > 0.0 and seconds < override_from + override_blend:
		m = _override_start.lerp(target, smoothstep(override_from, override_from + override_blend, seconds))
	if seconds > override_until:
		var back := hours(BLEND_HOURS)
		if seconds >= override_until + back:
			return auto_mix(seconds)
		return m.lerp(auto_mix(seconds), smoothstep(override_until, override_until + back, seconds))
	return m


## The weather id that rules at clock `seconds` (the override's while it
## holds, otherwise the spell's).
func current_id(seconds: float) -> StringName:
	if override_id != &"" and seconds >= override_from and seconds <= override_until:
		return override_id
	var d := spell_def(spell_index(seconds))
	return d.id if d != null else &""


## Sets the weather from now (clock seconds) for `for_hours` in-game hours
## (INF: until clear_override), blending in over `blend_seconds` (0: at once).
## False for an unknown id.
func set_override(id: StringName, now: float, for_hours: float = INF, blend_seconds: float = -1.0) -> bool:
	if not _by_id.has(id):
		return false
	_override_start = mix_at(now)
	override_id = id
	override_from = now
	override_until = INF if for_hours == INF else now + hours(for_hours)
	override_blend = hours(BLEND_HOURS) * 0.5 if blend_seconds < 0.0 else blend_seconds
	changed.emit()
	return true


## Hands the weather back to the spells from now (blending back).
func clear_override(now: float) -> void:
	if override_id == &"":
		return
	override_until = minf(override_until, now)
	changed.emit()


## Whether an override is set and not yet over at clock `seconds`.
func is_overridden(seconds: float) -> bool:
	return override_id != &"" and seconds <= override_until


func to_dict() -> Dictionary:
	if override_id == &"":
		return {}
	return {"id": String(override_id), "from": override_from, "until": override_until if override_until != INF else -1.0,
			"blend": override_blend, "start": _override_start.to_dict()}


func from_dict(d: Dictionary) -> void:
	override_id = StringName(str(d.get("id", "")))
	if override_id != &"" and not _by_id.has(override_id):
		override_id = &""
	override_from = float(d.get("from", 0.0))
	var until := float(d.get("until", -1.0))
	override_until = INF if until < 0.0 else until
	override_blend = float(d.get("blend", 0.0))
	var start: Variant = d.get("start", {})
	_override_start = WeatherMix.from_dict(start if start is Dictionary else {})
	changed.emit()
