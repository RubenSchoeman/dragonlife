class_name DragonSounds
extends Node3D
## Plays a dragon's body sounds (DragonSoundCues) through a few 3D players:
## wings, feet, mouth, voice. Child of the dragon, only on a machine with a
## screen (or added by a scenario). Pitch and carry follow the dragon's
## size. See docs/design/polish.md.

const CHANNELS := {
	DragonSoundCues.WING: &"Wings",
	DragonSoundCues.STEP: &"Feet", DragonSoundCues.LAND: &"Feet",
	DragonSoundCues.SPLASH: &"Feet", DragonSoundCues.PADDLE: &"Feet",
	DragonSoundCues.DIG: &"Mouth", DragonSoundCues.CHOMP: &"Mouth",
	DragonSoundCues.BITE: &"Mouth", DragonSoundCues.CLAW: &"Mouth",
	DragonSoundCues.BREATH: &"Mouth",
	DragonSoundCues.DEATH: &"Voice", DragonSoundCues.CALL: &"Voice",
	DragonSoundCues.HURT: &"Voice", DragonSoundCues.KNOCK: &"Voice",
}
## Loudness 0..1 maps to this many dB below full.
const QUIET_DB := 18.0

var dragon: Dragon
var cues := DragonSoundCues.new()
## Give hurt grunts from its health (the player's own dragon: this machine
## holds its vitals).
var hear_health := false
## Cue id -> times played (scenarios).
var played := {}
## Cue id -> times not played: the listener is deep in a cave and this
## dragon outside it (Ambience.heard_from).
var muted := {}

var _players := {}
var _rng := RandomNumberGenerator.new()


func _init(p_dragon: Dragon = null) -> void:
	dragon = p_dragon
	name = "Sounds"


func _ready() -> void:
	GameOptions.ensure_buses()
	_rng.randomize()
	for channel: StringName in [&"Wings", &"Feet", &"Mouth", &"Voice"]:
		var p := AudioStreamPlayer3D.new()
		p.name = channel
		p.bus = &"Effects"
		p.max_polyphony = 3
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		_players[channel] = p


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"dragon_sounds", t)


func _do_process(delta: float) -> void:
	if dragon == null:
		return
	_feed_state()
	for cue: Array in cues.update(delta):
		play(cue[0], cue[1])


## Plays sound `id` from this dragon at `loudness` (0..1). Returns whether
## a sound was started.
func play(id: StringName, loudness: float = 1.0) -> bool:
	var channel: StringName = CHANNELS.get(id, &"Voice")
	if id == DragonSoundCues.BREATH:
		# Its own ability's breath.
		id = dragon.ability.sound if dragon != null and dragon.ability != null else &""
	var def := SoundDef.load_by_id(id) if id != &"" else null
	if def == null:
		return false
	var heard := Ambience.heard_from(global_position) if is_inside_tree() else 1.0
	if heard <= 0.001:
		muted[id] = int(muted.get(id, 0)) + 1
		return false
	var stream := SoundBank.stream(id, _rng.randi())
	if stream == null:
		return false
	var p: AudioStreamPlayer3D = _players[channel]
	var size := maxf(dragon.size() if dragon != null else 1.0, 0.1)
	var pitch := 1.0 + _rng.randf_range(-def.pitch_jitter, def.pitch_jitter)
	if def.size_pitch:
		pitch /= sqrt(size)
	p.stream = stream
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	p.volume_db = def.volume_db - (1.0 - clampf(loudness, 0.0, 1.0)) * QUIET_DB + linear_to_db(heard)
	p.max_distance = def.max_distance * clampf(sqrt(size), 0.5, 2.0)
	p.unit_size = 10.0 * clampf(size, 0.3, 2.0)
	p.position = _channel_position(p.name)
	p.play()
	played[id] = int(played.get(id, 0)) + 1
	return true


func _feed_state() -> void:
	var d := dragon
	cues.mode = d.motion.mode
	cues.speed = d.motion.horizontal_speed()
	cues.vertical_speed = d.motion.velocity.y
	cues.flapping = d.motion.flapping
	cues.digging = d.digging
	cues.eating = d.eating
	cues.biting = d.bite_anim > 0.0
	cues.clawing = d.claw_anim > 0.0
	cues.tailing = d.tail_anim > 0.0
	cues.gusting = d.gust_anim > 0.0
	cues.dead = d.is_dead()
	cues.displaying = d.display_anim > 0.0
	cues.egg = d.is_egg()
	cues.wobbling = d.wobbling
	cues.breathing = d.breathing
	cues.health = d.vitals.health.value if hear_health else -1.0
	var anim := d.model.animator if d.model != null else null
	cues.external_phases = anim != null
	if anim != null:
		cues.flap_phase = anim.flap_phase()
		cues.walk_phase = anim.walk_phase()
		cues.run = anim.run_amount()


## Wings at the shoulders, the mouth ahead, feet on the ground.
func _channel_position(channel: StringName) -> Vector3:
	if dragon == null or dragon.is_egg():
		return Vector3.ZERO
	var def := dragon.def
	match channel:
		&"Feet":
			return Vector3.ZERO
		&"Mouth", &"Voice":
			return Vector3(0.0, def.leg_length + def.body_radius, -def.body_radius * 3.0)
	return Vector3(0.0, def.leg_length + def.body_radius * 1.5, 0.0)
