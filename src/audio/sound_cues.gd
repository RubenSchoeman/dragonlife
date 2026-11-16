class_name SoundCues
extends Node3D
## Plays one-off sounds at places in the world (the server's cues: a hit,
## an animal's cry, a growl; and the shots every machine flies) and flat
## sounds for this player alone (level up, the egg getting cold). A small
## pool of 3D players on the Effects bus. Child of Session; plays only on
## a machine with a local player. See docs/design/polish.md.

const POOL := 8
## Loudness 0..1 maps to this many dB below full (as DragonSounds).
const QUIET_DB := 18.0

## Cue id -> times played (scenarios and the multiplayer test).
var played := {}
## Cue id -> times not played: the listener is deep in a cave and the
## source outside it (Ambience.heard_from).
var muted := {}

var _pool: Array[AudioStreamPlayer3D] = []
var _flat: AudioStreamPlayer
var _next := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	GameOptions.ensure_buses()
	_rng.randomize()
	for i in POOL:
		var p := AudioStreamPlayer3D.new()
		p.name = "At%d" % i
		p.bus = &"Effects"
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		_pool.append(p)
	_flat = AudioStreamPlayer.new()
	_flat.name = "Flat"
	_flat.bus = &"Effects"
	_flat.max_polyphony = 3
	add_child(_flat)


## Plays sound `id` at `at` from a source of `size`. Returns whether it
## started (false for an unknown or empty id).
func play_at(id: StringName, at: Vector3, loudness: float = 1.0, size: float = 1.0) -> bool:
	var def := SoundDef.load_by_id(id) if id != &"" else null
	if def == null or _pool.is_empty():
		return false
	var heard := Ambience.heard_from(at)
	if heard <= 0.001:
		muted[id] = int(muted.get(id, 0)) + 1
		return false
	var stream := SoundBank.stream(id, _rng.randi())
	if stream == null:
		return false
	# The player that started longest ago (round robin).
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = stream
	p.pitch_scale = clampf(SoundCueRules.pitch(def, size) * (1.0 + _rng.randf_range(-def.pitch_jitter, def.pitch_jitter)), 0.25, 4.0)
	p.volume_db = def.volume_db - (1.0 - clampf(loudness, 0.0, 1.0)) * QUIET_DB + linear_to_db(heard)
	p.max_distance = SoundCueRules.reach(def, size)
	p.unit_size = 10.0 * clampf(size, 0.3, 2.0)
	p.global_position = at
	p.play()
	_count(id)
	return true


## Plays sound `id` for this player alone, not placed in the world.
func play_flat(id: StringName, loudness: float = 1.0) -> bool:
	var def := SoundDef.load_by_id(id) if id != &"" else null
	if def == null or _flat == null:
		return false
	_flat.stream = SoundBank.stream(id, _rng.randi())
	_flat.pitch_scale = 1.0 + _rng.randf_range(-def.pitch_jitter, def.pitch_jitter)
	_flat.volume_db = def.volume_db - (1.0 - clampf(loudness, 0.0, 1.0)) * QUIET_DB
	_flat.play()
	_count(id)
	return true


func count(id: StringName) -> int:
	return int(played.get(id, 0))


func _count(id: StringName) -> void:
	played[id] = int(played.get(id, 0)) + 1
