extends Scenario
## Owner request 2026-12-29 (feature/night-vision-fp-clip): in first person
## in a cave the view must not see through the walls, so the head keeps out
## of them; and the dragon gets night vision (G), upgraded by Night eyes
## (docs/design/night_vision.md). On cave level 1: the adult walks nose
## first into a narrow tunnel's wall, looks up into the roof and round into
## the wall, and the camera's eye never enters the rock (terrain_sdf); with
## a model drawn the neck pulls in. Then night vision comes on in the dark,
## goes off, and Night eyes reaches further. Shots (with a display):
## `wall_off`, `wall_on`.

const CAVE_LEVEL := 1
const START_STAGE := &"adult"

## Least terrain value at the eye allowed (m of air; the eye sphere is
## HeadClearance.EYE_RADIUS, the near plane 0.05 m).
const EYE_AIR := 0.05

var _worst := INF
var _inside_frames := 0
var _frames := 0
var _most_pull := 0.0


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var shape := world().shape as CaveLevelShape
	check(shape != null, "The world is a cave level")
	if shape == null:
		return
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var cam := main().dragon_camera
	cam.first_person = true
	check(cam.is_first_person(), "First person")

	# --- Into a narrow tunnel's wall ------------------------------------------
	var tunnel: Dictionary = shape.layout.tunnels_of(&"narrow")[0]
	var a: Vector3 = tunnel["a"]
	var b: Vector3 = tunnel["b"]
	var along := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var start := shape.place_of(tunnel["name"]) + Vector3.UP * 0.3
	check(await wait_for_area(start, 16.0, 30.0), "The tunnel loads")
	var wall_yaw := atan2(-side.x, -side.z)
	d.teleport(start, wall_yaw)
	check(await wait_for_landing(10.0), "The dragon stands in the tunnel")
	cam.yaw = wall_yaw
	cam.pitch = DragonCamera.REST_PITCH
	d.input.look_yaw = wall_yaw
	d.input.look_pitch = 0.0
	d.input.move = Vector2(0.0, 1.0)
	await _watch(3.0)
	d.input.move = Vector2.ZERO
	note("against_wall_m", d.global_position.distance_to(start))
	if not is_headless():
		await screenshot("wall_off")

	# Look up into the roof, then round along the wall.
	cam.pitch = DragonCamera.PITCH_MAX
	d.input.look_pitch = DragonCamera.PITCH_MAX - DragonCamera.REST_PITCH
	await _watch(1.5)
	cam.pitch = DragonCamera.REST_PITCH
	d.input.look_pitch = 0.0
	for turn: float in [DragonAnimator.LOOK_YAW_MAX, -DragonAnimator.LOOK_YAW_MAX]:
		cam.yaw = wrapf(d.motion.yaw + turn, -PI, PI)
		d.input.look_yaw = cam.yaw
		await _watch(1.5)
	note("eye_worst_air_m", _worst)
	note("eye_inside_frames", "%d of %d" % [_inside_frames, _frames])
	check(_frames > 100, "Watched the eye (%d frames)" % _frames)
	check(_inside_frames == 0, "The eye never entered the rock (%d of %d frames, worst %.2f m)" % [_inside_frames, _frames, _worst])
	if d.model != null:
		note("most_neck_pull", _most_pull)
		check(_most_pull > 0.1, "Nose to the wall, the neck pulled in (%.2f)" % _most_pull)

	# --- Night vision ---------------------------------------------------------
	var nv := main().night_vision
	check(nv != null, "A dragon has night vision")
	if nv == null:
		return
	world().cave_sense.measure(cam.global_position)
	note("cave", world().cave_sense.describe())
	nv.darkness_override = 1.0
	check(nv.strength < 0.01, "Off at first")
	var press := InputEventAction.new()
	press.action = &"night_vision"
	press.pressed = true
	Input.parse_input_event(press)
	await wait_frames(2)
	check(nv.on, "G turns it on")
	await wait_seconds(NightVisionRules.FADE + 0.3)
	note("on", nv.describe())
	check(nv.strength > 0.95, "In the dark it shows fully (%s)" % nv.describe())
	var sky := world().sky
	if sky != null:
		check(sky.night_vision > 0.95, "The sky rig gets it")
		check(sky.environment.ambient_light_energy >= NightVisionRules.AMBIENT * 0.95,
				"The ambient light is lifted (%.2f)" % sky.environment.ambient_light_energy)
		check(sky.environment.adjustment_enabled, "Colour is taken out")
		check(sky.environment.fog_density < SkyRig.CAVE_FOG_DENSITY * 0.6,
				"The cave fog is thinned to the reach (%.4f)" % sky.environment.fog_density)
	if not is_headless():
		await screenshot("wall_on")
	nv.darkness_override = 0.0
	await wait_frames(3)
	check(nv.strength < 0.01, "On a bright day it does nothing (%s)" % nv.describe())
	nv.darkness_override = 1.0
	note("off", DebugConsole.execute("nightvision off"))
	await wait_seconds(NightVisionRules.FADE + 0.3)
	check(nv.strength < 0.01, "Turned off it fades out (%s)" % nv.describe())

	# --- Night eyes ---------------------------------------------------------
	var reach := d.def.night_range
	note("xp", DebugConsole.execute("xp set 100000"))
	for i in 3:
		note("upgrade_%d" % i, DebugConsole.execute("upgrade night_eyes"))
		await wait_physics_frames(5)
	d = dragon()
	note("reach", "%.0f -> %.0f m" % [reach, d.def.night_range])
	check(reach >= 59.0, "A hatched dragon sees about 60 m (%.0f)" % reach)
	check(d.def.night_range > reach * 1.5, "Night eyes reaches further (%.0f -> %.0f m)" % [reach, d.def.night_range])
	check(d.def.night_sight > 1.5, "and sees more brightly (%.2f)" % d.def.night_sight)
	nv.darkness_override = -1.0


## Watches the camera's eye for `seconds`: how much air is round it.
func _watch(seconds: float) -> void:
	var cam := main().dragon_camera
	var d := dragon()
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await wait_frames(1)
		var air := world().terrain_sdf(cam.global_position)
		_worst = minf(_worst, air)
		_frames += 1
		if air < EYE_AIR:
			_inside_frames += 1
		if d.model != null:
			_most_pull = maxf(_most_pull, d.model.animator.head_pull)
