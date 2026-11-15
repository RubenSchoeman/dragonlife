class_name Music
extends Node
## The score: a slow generative piece now and then, with quiet stretches
## between. A drone on the mood's root under pad chords and a melody that
## walks a pentatonic scale (MusicComposer, seeded from the world seed and
## the piece's number); calmer at night, another mode in danger (hurt, low
## health, a wild dragon growling near). Worked out on this machine from
## what it already has (its dragon's vitals, the cues it heard, the clock):
## nothing is networked, a dedicated server has none. Plays on the Music
## bus. Child of Main. See docs/design/polish.md "Music".

const QUIET := &"quiet"
const PLAYING := &"playing"
## Players for notes (pads ring for seconds, so they overlap).
const VOICES := 8
## Seconds between looks at the danger and the clock.
const MEASURE_EVERY := 0.25
## Seconds for the drone to glide most of the way to a new level.
const GLIDE := 2.0
## Danger must last this long (s) before quiet is broken for it.
const DANGER_START := 1.0

var world: World
## The listener's dragon (danger comes from its vitals); may be null.
var dragon: Dragon
## Cues heard on this machine (a wild dragon's growl); may be null.
var cues: SoundCues

var state := QUIET
var mood: StringName = MusicRules.DAY
## A mood forced by the `music mood` command (&"" = by the moment).
var forced_mood: StringName = &""
var danger := 0.0
## Seconds of quiet left, or of the piece left.
var gap_left := MusicRules.FIRST_GAP
var piece_left := 0.0
## Pieces begun this run (each has its own seed).
var pieces := 0
## Notes played, by instrument, and the last notes as {sound, semitones,
## mood} (scenarios and the `music` command).
var played := {}
var history: Array = []
var drone_level := 0.0

var composer := MusicComposer.new()
var _drone: AudioStreamPlayer
var _drone_semitone := 0
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _beat_left := 0.0
var _since_measure := INF
var _since_hurt := INF
var _since_growl := INF
var _danger_for := 0.0
var _last_health := -1.0
var _last_growls := 0
var _piece_in_danger := false
var _baking := {}
var _rng := RandomNumberGenerator.new()


func _init(p_world: World = null, p_dragon: Dragon = null, p_cues: SoundCues = null) -> void:
	world = p_world
	dragon = p_dragon
	cues = p_cues


func _ready() -> void:
	GameOptions.ensure_buses()
	_rng.seed = hash("music/%d" % (world.world_seed if world != null else 0))
	_drone = AudioStreamPlayer.new()
	_drone.name = "Drone"
	_drone.bus = &"Music"
	_drone.volume_db = -80.0
	add_child(_drone)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.name = "Voice%d" % i
		p.bus = &"Music"
		add_child(p)
		_voices.append(p)
	for id: StringName in sound_ids():
		if not SoundBank.is_baked(id):
			_baking[id] = SoundBank.bake_in_background(id)
	if not _baking.has(MusicRules.DRONE):
		_start_drone()


## Every instrument. Baked on worker threads when the music starts, not at
## game start.
static func sound_ids() -> Array[StringName]:
	return [MusicRules.DRONE, MusicRules.PAD, MusicRules.PLUCK, MusicRules.BELL]


func is_ready() -> bool:
	return _baking.is_empty()


func _exit_tree() -> void:
	for id: StringName in _baking:
		SoundBank.finish_background(id, int(_baking[id]))
	_baking.clear()


func _start_drone() -> void:
	_drone.stream = SoundBank.stream(MusicRules.DRONE)
	if _drone.stream != null:
		_drone.play()


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"music", t)


func _do_process(delta: float) -> void:
	for id: StringName in _baking.keys():
		var task := int(_baking[id])
		if task < 0 or WorkerThreadPool.is_task_completed(task):
			_baking.erase(id)
			SoundBank.finish_background(id, task)
			if id == MusicRules.DRONE:
				_start_drone()
	_since_hurt += delta
	_since_growl += delta
	_since_measure += delta
	if _since_measure >= MEASURE_EVERY:
		_measure(_since_measure if _since_measure < 10.0 else 0.0)
		_since_measure = 0.0
	if not is_ready():
		return
	if state == QUIET:
		gap_left -= delta
		if gap_left <= 0.0 or (mood == MusicRules.DANGER and _danger_for >= DANGER_START):
			start_piece()
	else:
		piece_left -= delta
		if mood == MusicRules.DANGER:
			piece_left = maxf(piece_left, MusicRules.DANGER_OUTRO)
		elif _piece_in_danger:
			piece_left = minf(piece_left, MusicRules.DANGER_OUTRO)
		if piece_left <= 0.0:
			stop_piece()
		else:
			_beat_left -= delta
			if _beat_left <= 0.0:
				_play_beat()
				_beat_left += float(MusicRules.mood_def(mood)["step"])
				_beat_left = maxf(_beat_left, 0.05)
	_glide_drone(delta)


func _measure(_dt: float) -> void:
	var dead := false
	var health := 1.0
	if dragon != null and is_instance_valid(dragon) and dragon.vitals != null:
		var h := dragon.vitals.health
		dead = dragon.is_dead() or dragon.is_egg()
		health = h.fraction()
		if _last_health >= 0.0 and _last_health - h.value >= MusicRules.HURT_MIN:
			_since_hurt = 0.0
		_last_health = h.value
	if cues != null and is_instance_valid(cues):
		var growls := cues.count(&"growl")
		if growls > _last_growls:
			_since_growl = 0.0
		_last_growls = growls
	danger = MusicRules.danger(health, _since_hurt, _since_growl, dead)
	var daylight := world.clock.daylight() if world != null and world.clock != null else 1.0
	var was := mood
	mood = forced_mood if forced_mood != &"" else MusicRules.mood_for(daylight, danger)
	_danger_for = _danger_for + MEASURE_EVERY if mood == MusicRules.DANGER else 0.0
	if mood == MusicRules.DANGER and state == PLAYING:
		_piece_in_danger = true
	if was != mood and state == PLAYING:
		_beat_left = minf(_beat_left, float(MusicRules.mood_def(mood)["step"]))


## Begins a piece now (between quiet stretches; the `music play` command).
func start_piece() -> void:
	pieces += 1
	state = PLAYING
	_piece_in_danger = mood == MusicRules.DANGER
	piece_left = MusicRules.piece_seconds(_rng.randf())
	composer.restart(hash("%d/piece/%d" % [world.world_seed if world != null else 0, pieces]))
	_beat_left = 0.5


## Ends the piece: the drone fades, quiet until the next one.
func stop_piece() -> void:
	gap_left = MusicRules.gap_seconds(_rng.randf(), _piece_in_danger)
	state = QUIET
	_piece_in_danger = false
	piece_left = 0.0


func _play_beat() -> void:
	for note: Dictionary in composer.next_beat(mood):
		play_note(StringName(note["sound"]), int(note["semitones"]), float(note["loudness"]))


## Plays instrument `sound` `semitones` above C at `loudness` 0..1 in the
## current mood. Returns whether it started.
func play_note(sound: StringName, semitones: int, loudness: float) -> bool:
	var def := SoundDef.load_by_id(sound)
	if def == null or _baking.has(sound) or _voices.is_empty():
		return false
	var p := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	p.stream = SoundBank.stream(sound)
	p.pitch_scale = clampf(MusicRules.pitch(semitones), 0.25, 4.0)
	p.volume_db = MusicRules.note_db(mood, loudness, def.volume_db)
	p.play()
	played[sound] = int(played.get(sound, 0)) + 1
	history.append({"sound": sound, "semitones": semitones, "mood": mood})
	if history.size() > 64:
		history.pop_front()
	return true


func _glide_drone(delta: float) -> void:
	if _drone == null or _drone.stream == null:
		return
	var wanted := 0.0
	var at := MusicRules.drone_semitone(mood)
	if state == PLAYING:
		wanted = float(MusicRules.mood_def(mood)["drone"]) if at == _drone_semitone else 0.0
	# A new root: fade out, change pitch while silent, fade back in.
	if at != _drone_semitone and drone_level < 0.03:
		_drone_semitone = at
		_drone.pitch_scale = MusicRules.pitch(at)
	var k := 1.0 - exp(-3.0 * delta / GLIDE)
	if at != _drone_semitone:
		k = 1.0 - exp(-3.0 * delta / 0.5)  # quickly out of the old root
	drone_level = lerpf(drone_level, wanted, k)
	var def := SoundDef.load_by_id(MusicRules.DRONE)
	_drone.volume_db = MusicRules.note_db(mood, drone_level, def.volume_db if def != null else 0.0)


func notes_played() -> int:
	var n := 0
	for id: StringName in played:
		n += int(played[id])
	return n


## One line on the music now (the `music` command).
func describe() -> String:
	var when := "%.0f s of quiet left" % gap_left if state == QUIET else "%.0f s of the piece left" % piece_left
	return "%s, mood %s%s (danger %.1f), %s, piece %d, drone %.2f, notes %s" % [
		state, mood, " (forced)" if forced_mood != &"" else "", danger, when, pieces, drone_level, played]
