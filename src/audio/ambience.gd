class_name Ambience
extends Node3D
## The world's background sound where this machine's listener (its camera)
## is: wind by the air rushing past the player's body (its velocity against the
## breeze and a storm's gusts, so turning or zooming the camera is never
## wind), the sea and lakes nearby, birds by day and
## insects by night by biome; in a cave every sound echoes and the world
## outside fades away (`outside_gain`). Worked out here
## from the seed's terrain formula, the clock and the camera alone: nothing
## is networked, and a dedicated server has none. Child of Main.
## See docs/design/polish.md "Ambience".

## Seconds between measurements of the place (the loops glide between them).
const MEASURE_EVERY := 0.25
## Seconds for a loop to glide most of the way to a new level.
const GLIDE := 0.6
## The cave round the body is measured this far over its feet (m).
const EAR_UP := 1.0
## 3D players for the calls.
const CALL_POOL := 4

## The ambience of this machine's player (null: none, e.g. a server), for
## the players of other sounds to ask how much of a source is heard.
static var current: Ambience

var world: World
## Multiplier on how often wildlife calls (scenarios and play-testers).
var busy := 1.0
## Where the sound is heard from (null: the current camera).
var listener: Node3D

## What was measured last, for the `ambience` command and scenarios.
var biome: StringName = &""
var speed := 0.0
## Air past the body (m/s) and the storm wind's own speed there (m/s, times
## its exposure; 0 outside a storm), as measured last; past the ear when
## there is no body to follow (`_wind_body`).
var air := 0.0
var wind_speed := 0.0
var height := 0.0
var depth := 0.0
var enclosure := 0.0
var in_cave := 0.0
var daylight := 1.0
## Loop id -> wanted level (0..1), and the level it plays at now.
var targets := {}
var levels := {}
## The echo's wet level now (glides to AmbienceRules.echo(in_cave)).
var echo := 0.0
## Calls a second by kind ("day", "night").
var rates := {}
## Sound id -> calls played.
var played := {}

var _loops := {}
## Sound id -> worker task baking it.
var _baking := {}
var _calls: Array[AudioStreamPlayer3D] = []
var _next_call := 0
var _waits := {"day": INF, "night": INF}
var _since_measure := INF
var _last_pos := Vector3.INF
var _ear_velocity := Vector3.ZERO
## Loop id -> wanted pitch, glided to like the levels.
var _pitch_targets := {}
var _breeze := WindField.new()
var _breeze_t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(p_world: World = null) -> void:
	world = p_world


func _ready() -> void:
	top_level = true
	GameOptions.ensure_buses()
	_rng.randomize()
	current = self
	if world != null:
		_breeze = WindField.new(world.world_seed)
	for id: StringName in AmbienceRules.LOOPS:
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
	_breeze_t += delta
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
		# A silent loop is paused: it costs no mixing.
		p.stream_paused = float(levels[id]) <= 0.001 and float(targets[id]) <= 0.001
		if _pitch_targets.has(id):
			p.pitch_scale = lerpf(p.pitch_scale, float(_pitch_targets[id]), k)
	echo = lerpf(echo, AmbienceRules.echo(in_cave), k)
	_set_echo(echo)
	for kind: String in _waits:
		_waits[kind] = float(_waits[kind]) - delta
		if float(_waits[kind]) <= 0.0:
			_call(kind, at)
			_waits[kind] = AmbienceRules.next_wait(float(rates.get(kind, 0.0)), _rng.randf())


## Every sound the ambience plays: its loops and every biome's calls.
## Baked on worker threads when it starts, not at game start.
static func sound_ids() -> Array[StringName]:
	var out: Array[StringName] = AmbienceRules.LOOPS.duplicate()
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
	if current == self:
		current = null
	_set_echo(0.0)
	for id: StringName in _baking:
		SoundBank.finish_background(id, int(_baking[id]))
	_baking.clear()


func _ear() -> Vector3:
	if listener != null and is_instance_valid(listener):
		return listener.global_position
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam != null else Vector3.ZERO


## The body the wind is felt by: the local player's, however far the camera
## is from it. Null in the free camera (or with a `listener` set), which
## hears the wind of its own flight.
func _wind_body() -> CharacterBody3D:
	var m := get_parent() as Main
	if m == null or listener != null or m.is_freecam():
		return null
	return m.body if is_instance_valid(m.body) and m.body.is_inside_tree() else null


## How far in a cave `pos` is (0..1), by the same measure as the camera's.
func _cave_at(pos: Vector3) -> float:
	var down := world.shape.height_at(pos.x, pos.z) - pos.y
	if down < AmbienceRules.CAVE_DEPTH:
		return 0.0
	return CaveRules.level(down, NestSurvey.enclosure_at(world.terrain_sdf, pos),
			CaveRules.sky_open(world.terrain_sdf, world.shape.height_at, pos) if down >= CaveRules.DEEP_FROM else 1.0)


func _measure(at: Vector3, dt: float) -> void:
	var shape := world.shape
	if _last_pos != Vector3.INF and dt > 0.0:
		# Smoothed, so one jump of the camera is not a gale.
		_ear_velocity = _ear_velocity.lerp((at - _last_pos) / dt, 0.5)
	_last_pos = at
	var body := _wind_body()
	var velocity := body.velocity if body != null else _ear_velocity
	speed = velocity.length()
	var ground := shape.height_at(at.x, at.z)
	height = maxf(at.y - maxf(ground, TerrainShape.SEA_LEVEL), 0.0)
	depth = maxf(ground - at.y, 0.0)
	# The camera's cave measure when the ear is there (CaveSense), so a cavern
	# too big for the enclosure's reach still counts; else measured here.
	var sense := world.cave_sense
	if sense != null and sense.at != Vector3.INF and sense.at.distance_to(at) < 2.0:
		enclosure = sense.enclosure
		in_cave = sense.target
	else:
		enclosure = NestSurvey.enclosure_at(world.terrain_sdf, at) if depth >= AmbienceRules.CAVE_DEPTH else 0.0
		in_cave = CaveRules.level(depth, enclosure, CaveRules.sky_open(world.terrain_sdf, shape.height_at, at) if depth >= CaveRules.DEEP_FROM else 1.0)
	daylight = world.clock.daylight()
	var b := world.biome_at(at.x, at.z)
	biome = b.id if b != null else &""
	var storm := world.weather_layer.storm_level if world.weather_layer != null else 0.0
	# The wind at the body (the free camera: at the ear), so the camera's
	# place does not change it either: the fair-weather breeze with its
	# travelling gusts, and a storm's (StormWind: the same gusts the flight feels).
	var felt_at := at
	var felt_height := height
	var felt_cave := in_cave
	if body != null:
		felt_at = body.global_position
		felt_height = maxf(felt_at.y - maxf(shape.height_at(felt_at.x, felt_at.z), TerrainShape.SEA_LEVEL), 0.0)
		felt_cave = _cave_at(felt_at + Vector3.UP * EAR_UP)
	var b2 := _breeze.at(_breeze_t)
	var gust := WindField.gust(b2, Vector2(felt_at.x, felt_at.z), _breeze_t)
	var wind := Vector3(b2.x, 0.0, b2.y) * gust * AmbienceRules.BREEZE_MS
	var gale := Vector3.ZERO
	var in_storm := 0.0
	if world.storm != null and world.storm.active() and world.storm.is_on(world.clock.seconds):
		gale = world.storm.wind_at(felt_at, world.clock.seconds)
		in_storm = world.storm.strength_at(Vector2(felt_at.x, felt_at.z), world.clock.seconds)
	var exposed := AmbienceRules.exposure(felt_height, felt_cave)
	wind = (wind + gale) * exposed
	# Only a storm's wind howls; fair weather only breathes.
	wind_speed = gale.length() * exposed
	air = AmbienceRules.air_speed(velocity, wind)
	targets[AmbienceRules.WIND] = AmbienceRules.breeze(air, felt_cave)
	targets[AmbienceRules.WIND_RUSH] = AmbienceRules.rush(air, felt_cave)
	targets[AmbienceRules.WIND_HOWL] = AmbienceRules.howl(wind_speed, in_storm, felt_cave)
	_pitch_targets[AmbienceRules.WIND] = AmbienceRules.breeze_pitch(air)
	_pitch_targets[AmbienceRules.WIND_RUSH] = AmbienceRules.rush_pitch(air)
	_pitch_targets[AmbienceRules.WIND_HOWL] = AmbienceRules.howl_pitch(wind_speed)
	var rain := 0.0
	if world.weather_layer != null:
		rain = world.weather_layer.rain_level
	elif world.weather != null:
		rain = world.weather.mix_at(world.clock.seconds).rain
	# The deck's rain covers a cave mouth too: use the weather, muffled by the cave.
	if world.weather_layer != null and in_cave > 0.0:
		rain = maxf(world.weather_layer.mix.rain * world.weather_layer.below, storm * world.storm.def.rain if storm > 0.0 else 0.0)
	targets[AmbienceRules.RAIN] = AmbienceRules.rain(rain, in_cave, depth)
	targets[AmbienceRules.RAIN_HEAVY] = AmbienceRules.rain_heavy(rain, in_storm, in_cave, depth)
	_pitch_targets[AmbienceRules.RAIN] = AmbienceRules.rain_pitch(in_cave)
	_pitch_targets[AmbienceRules.RAIN_HEAVY] = AmbienceRules.rain_pitch(in_cave)
	targets[AmbienceRules.WATER] = AmbienceRules.water(AmbienceRules.water_nearness(shape.water_depth_at, at, TerrainShape.SEA_LEVEL), in_cave)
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
	var b := world.biomes.get_by_id(biome) if biome != &"" else null
	if b == null:
		return
	var id := AmbienceRules.pick(b.day_calls if kind == "day" else b.night_calls, _rng.randf())
	var place := at + AmbienceRules.call_offset(_rng.randf(), _rng.randf())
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


## How much of a sound from `at` this listener hears (0..1): the world
## outside fades as it goes into a cave (AmbienceRules.outside_gain).
func gain_from(at: Vector3) -> float:
	if in_cave <= 0.0 or world == null or world.shape == null:
		return 1.0
	var source_depth := world.shape.height_at(at.x, at.z) - at.y
	return AmbienceRules.outside_gain(in_cave, source_depth, at.distance_to(_ear()))


## `gain_from` of this machine's ambience; 1 when there is none.
static func heard_from(at: Vector3) -> float:
	if current == null or not is_instance_valid(current):
		return 1.0
	return current.gain_from(at)


## The echo on the Effects bus (a reverb, bypassed outside caves). Music is
## on its own bus and does not echo.
static func _set_echo(wet: float) -> void:
	var bus := AudioServer.get_bus_index(&"Effects")
	if bus < 0:
		return
	var idx := -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectReverb:
			idx = i
			break
	if idx < 0:
		if wet <= 0.005:
			return
		var rev := AudioEffectReverb.new()
		rev.room_size = 0.85
		rev.damping = 0.35
		rev.predelay_msec = 70.0
		rev.predelay_feedback = 0.35
		rev.spread = 0.8
		rev.hipass = 0.1
		rev.dry = 1.0
		AudioServer.add_bus_effect(bus, rev)
		idx = AudioServer.get_bus_effect_count(bus) - 1
	var effect := AudioServer.get_bus_effect(bus, idx) as AudioEffectReverb
	effect.wet = wet
	AudioServer.set_bus_effect_enabled(bus, idx, wet > 0.005)


## The echo's wet level on the Effects bus now (0 when bypassed).
static func echo_on_bus() -> float:
	var bus := AudioServer.get_bus_index(&"Effects")
	if bus < 0:
		return 0.0
	for i in AudioServer.get_bus_effect_count(bus):
		var e := AudioServer.get_bus_effect(bus, i)
		if e is AudioEffectReverb:
			return (e as AudioEffectReverb).wet if AudioServer.is_bus_effect_enabled(bus, i) else 0.0
	return 0.0


func calls_played() -> int:
	var n := 0
	for id: StringName in played:
		n += int(played[id])
	return n


## One line on what is heard here (the `ambience` command).
func describe() -> String:
	return "%s, %s, speed %.0f m/s, %.0f m up, %.1f m down (enclosure %.2f) | air %.0f m/s, storm wind %.0f m/s: breeze %.2f, rush %.2f, howl %.2f | rain %.2f, downpour %.2f | water %.2f, cave %.2f, echo %.2f | calls/min day %.1f, night %.1f | played %s" % [
		biome if biome != &"" else &"?", "day" if daylight > 0.5 else "night", speed, height, depth, enclosure,
		air, wind_speed, float(levels[AmbienceRules.WIND]), float(levels[AmbienceRules.WIND_RUSH]), float(levels[AmbienceRules.WIND_HOWL]),
		float(levels[AmbienceRules.RAIN]), float(levels[AmbienceRules.RAIN_HEAVY]), float(levels[AmbienceRules.WATER]), in_cave, echo,
		float(rates.get("day", 0.0)) * 60.0, float(rates.get("night", 0.0)) * 60.0,
		played]
