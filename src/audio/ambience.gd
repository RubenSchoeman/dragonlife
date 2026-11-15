class_name Ambience
extends Node3D
## The world's background sound where this machine's listener (its camera)
## is: wind by speed and height, the sea and lakes nearby, birds by day and
## insects by night by biome, and a cave's hum and drips. Worked out here
## from the seed's terrain formula, the clock and the camera alone: nothing
## is networked, and a dedicated server has none. Child of Main.
## See docs/design/polish.md "Ambience".

## Seconds between measurements of the place (the loops glide between them).
const MEASURE_EVERY := 0.25
## Seconds for a loop to glide most of the way to a new level.
const GLIDE := 0.6
## 3D players for the calls.
const CALL_POOL := 4

var world: World
## Multiplier on how often wildlife calls (scenarios and play-testers).
var busy := 1.0
## Where the sound is heard from (null: the current camera).
var listener: Node3D

## What was measured last, for the `ambience` command and scenarios.
var biome: StringName = &""
var speed := 0.0
var height := 0.0
var depth := 0.0
var enclosure := 0.0
var in_cave := 0.0
var daylight := 1.0
## Loop id -> wanted level (0..1), and the level it plays at now.
var targets := {}
var levels := {}
## Calls a second by kind ("day", "night", "drip").
var rates := {}
## Sound id -> calls played.
var played := {}

var _loops := {}
## Sound id -> worker task baking it.
var _baking := {}
var _calls: Array[AudioStreamPlayer3D] = []
var _next_call := 0
var _waits := {"day": INF, "night": INF, "drip": INF}
var _since_measure := INF
var _last_pos := Vector3.INF
var _rng := RandomNumberGenerator.new()


func _init(p_world: World = null) -> void:
	world = p_world


func _ready() -> void:
	top_level = true
	GameOptions.ensure_buses()
	_rng.randomize()
	for id: StringName in [AmbienceRules.WIND, AmbienceRules.WATER, AmbienceRules.CAVE]:
		var p := AudioStreamPlayer.new()
		p.name = String(id).capitalize().replace(" ", "")
		p.bus = &"Effects"
		p.volume_db = -80.0
		add_child(p)
		_loops[id] = p
		targets[id] = 0.0
		levels[id] = 0.0
	for id: StringName in sound_ids():
		if not SoundBank.is_baked(id):
			_baking[id] = SoundBank.bake_in_background(id)
	for id: StringName in _loops:
		if not _baking.has(id):
			_start_loop(id)
	for i in CALL_POOL:
		var c := AudioStreamPlayer3D.new()
		c.name = "Call%d" % i
		c.bus = &"Effects"
		c.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		c.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		c.unit_size = 12.0
		c.max_distance = AmbienceRules.CALL_FAR * 2.0
		add_child(c)
		_calls.append(c)


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"ambience", t)


func _do_process(delta: float) -> void:
	if world == null or world.shape == null:
		return
	for id: StringName in _baking.keys():
		var task := int(_baking[id])
		if task < 0 or WorkerThreadPool.is_task_completed(task):
			_baking.erase(id)
			SoundBank.finish_background(id, task)
			if _loops.has(id):
				_start_loop(id)
	var at := _ear()
	_since_measure += delta
	if _since_measure >= MEASURE_EVERY:
		_measure(at, _since_measure if _since_measure < 10.0 else 0.0)
		_since_measure = 0.0
	var k := 1.0 - exp(-3.0 * delta / GLIDE)
	for id: StringName in _loops:
		levels[id] = lerpf(float(levels[id]), float(targets[id]), k)
		var p: AudioStreamPlayer = _loops[id]
		if p.stream == null:
			continue
		var def := SoundDef.load_by_id(id)
		p.volume_db = AmbienceRules.level_db(float(levels[id]), def.volume_db if def != null else 0.0)
	(_loops[AmbienceRules.WIND] as AudioStreamPlayer).pitch_scale = AmbienceRules.wind_pitch(speed)
	for kind: String in _waits:
		_waits[kind] = float(_waits[kind]) - delta
		if float(_waits[kind]) <= 0.0:
			_call(kind, at)
			_waits[kind] = AmbienceRules.next_wait(float(rates.get(kind, 0.0)), _rng.randf())


## Every sound the ambience plays: its loops, the drip and every biome's
## calls. Baked on worker threads when it starts, not at game start.
static func sound_ids() -> Array[StringName]:
	var out: Array[StringName] = [AmbienceRules.WIND, AmbienceRules.WATER, AmbienceRules.CAVE, AmbienceRules.DRIP]
	for b: BiomeDef in ContentRegistry.all("biomes"):
		for calls: Dictionary in [b.day_calls, b.night_calls]:
			for id: Variant in calls:
				var sid := StringName(str(id))
				if not out.has(sid):
					out.append(sid)
	return out


func _start_loop(id: StringName) -> void:
	var p: AudioStreamPlayer = _loops[id]
	p.stream = SoundBank.stream(id)
	if p.stream != null:
		p.play()


## True when every sound of the ambience is baked (the loops playing).
func is_ready() -> bool:
	return _baking.is_empty()


func _exit_tree() -> void:
	for id: StringName in _baking:
		SoundBank.finish_background(id, int(_baking[id]))
	_baking.clear()


func _ear() -> Vector3:
	if listener != null and is_instance_valid(listener):
		return listener.global_position
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam != null else Vector3.ZERO


func _measure(at: Vector3, dt: float) -> void:
	var shape := world.shape
	if _last_pos != Vector3.INF and dt > 0.0:
		# Smoothed, so one jump of the camera is not a gale.
		speed = lerpf(speed, at.distance_to(_last_pos) / dt, 0.5)
	_last_pos = at
	var ground := shape.height_at(at.x, at.z)
	height = maxf(at.y - maxf(ground, TerrainShape.SEA_LEVEL), 0.0)
	depth = maxf(ground - at.y, 0.0)
	enclosure = NestSurvey.enclosure_at(world.terrain_sdf, at) if depth >= AmbienceRules.CAVE_DEPTH else 0.0
	in_cave = AmbienceRules.cave(depth, enclosure)
	daylight = world.clock.daylight()
	var b := world.biome_at(at.x, at.z)
	biome = b.id if b != null else &""
	targets[AmbienceRules.WIND] = AmbienceRules.wind(speed, height, in_cave)
	targets[AmbienceRules.WATER] = AmbienceRules.water(AmbienceRules.water_nearness(shape.water_depth_at, at, TerrainShape.SEA_LEVEL), in_cave)
	targets[AmbienceRules.CAVE] = in_cave
	var old := rates
	rates = AmbienceRules.call_rates(b, daylight, in_cave, height)
	for kind: String in rates:
		rates[kind] = float(rates[kind]) * busy
	# A kind that was silent, or got much busier, draws a new wait now.
	for kind: String in rates:
		var r := float(rates[kind])
		if r > 0.0 and (float(_waits[kind]) == INF or r > float(old.get(kind, 0.0)) * 2.0):
			_waits[kind] = AmbienceRules.next_wait(r, _rng.randf())
		elif r <= 0.0:
			_waits[kind] = INF


func _call(kind: String, at: Vector3) -> void:
	var id: StringName = &""
	var place := at
	if kind == "drip":
		id = AmbienceRules.DRIP
		place = at + AmbienceRules.call_offset(_rng.randf(), 0.0) * 0.4 + Vector3.UP * 2.0
	else:
		var b := world.biomes.get_by_id(biome) if biome != &"" else null
		if b == null:
			return
		id = AmbienceRules.pick(b.day_calls if kind == "day" else b.night_calls, _rng.randf())
		place = at + AmbienceRules.call_offset(_rng.randf(), _rng.randf())
		var ground := maxf(world.shape.height_at(place.x, place.z), TerrainShape.SEA_LEVEL)
		place.y = ground + (_rng.randf_range(2.0, 8.0) if kind == "day" else _rng.randf_range(0.3, 1.5))
	play_call(id, place)


## Plays wildlife sound `id` at `place`. Returns whether it started.
func play_call(id: StringName, place: Vector3) -> bool:
	var def := SoundDef.load_by_id(id) if id != &"" else null
	if def == null or _calls.is_empty() or _baking.has(id):
		return false
	var p := _calls[_next_call]
	_next_call = (_next_call + 1) % _calls.size()
	p.stream = SoundBank.stream(id, _rng.randi())
	p.volume_db = def.volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-def.pitch_jitter, def.pitch_jitter)
	p.max_distance = maxf(def.max_distance, AmbienceRules.CALL_FAR * 1.5)
	p.global_position = place
	p.play()
	played[id] = int(played.get(id, 0)) + 1
	return true


func calls_played() -> int:
	var n := 0
	for id: StringName in played:
		n += int(played[id])
	return n


## One line on what is heard here (the `ambience` command).
func describe() -> String:
	return "%s, %s, speed %.0f m/s, %.0f m up, %.1f m down (enclosure %.2f) | wind %.2f, water %.2f, cave %.2f | calls/min day %.1f, night %.1f, drip %.1f | played %s" % [
		biome if biome != &"" else &"?", "day" if daylight > 0.5 else "night", speed, height, depth, enclosure,
		float(levels[AmbienceRules.WIND]), float(levels[AmbienceRules.WATER]), float(levels[AmbienceRules.CAVE]),
		float(rates.get("day", 0.0)) * 60.0, float(rates.get("night", 0.0)) * 60.0, float(rates.get("drip", 0.0)) * 60.0,
		played]
