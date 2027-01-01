extends Scenario
## The wind is the dragon's, not the camera's: zoomed out all the way and
## spun fast, the follow camera makes no wind (owner, 2027-01-01); the
## dragon's own speed still does. See docs/design/polish.md "Ambience".
const TAGS := []

const TEST_LEVEL := true


func timeout_seconds() -> float:
	return 90.0


## Spins the zoomed-out camera (or not) for `seconds`; the loudest rush and
## the most air measured meanwhile, and how fast the camera itself went.
func _listen(amb: Ambience, spin: float, seconds: float) -> Dictionary:
	var cam := main().dragon_camera
	var out := {"rush": 0.0, "air": 0.0, "camera_ms": 0.0}
	for i in int(seconds * 60.0):
		cam.yaw = wrapf(cam.yaw + spin / 60.0, -PI, PI)
		cam.pitch = -0.6 + 0.5 * sin(i * 0.1) if spin != 0.0 else cam.pitch
		await wait_frames(1)
		out.rush = maxf(out.rush, float(amb.targets[AmbienceRules.WIND_RUSH]))
		out.air = maxf(out.air, amb.air)
		out.camera_ms = maxf(out.camera_ms, amb._ear_velocity.length())
	return out


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(), "The dragon lands")
	DebugConsole.execute("grow adult")
	var amb := main().ensure_ambience()
	var cam := main().dragon_camera
	cam.distance = cam.max_distance
	await wait_seconds(2.5)
	check(cam.global_position.distance_to(d.global_position) > 30.0, "Zoomed out, the camera is far off (%.0f m)" % cam.global_position.distance_to(d.global_position))

	var spun: Dictionary = await _listen(amb, 4.0, 3.0)
	note("spun", spun)
	check(spun.camera_ms > 20.0, "The camera swings fast (%.0f m/s)" % spun.camera_ms)
	check(spun.rush == 0.0, "and no air rushes (%.2f)" % spun.rush)
	check(spun.air < AmbienceRules.BREEZE_MS * 2.0, "Only the breeze is felt (%.1f m/s)" % spun.air)
	check(amb.speed < 1.0, "The dragon stands still (%.1f m/s)" % amb.speed)

	# The dragon's own speed, with the camera still: the ambience reads the
	# body's velocity, set by hand after each physics tick.
	d.set_physics_process(false)
	d.velocity = Vector3(40.0, 0.0, 0.0)
	var flown: Dictionary = await _listen(amb, 0.0, 1.0)
	note("flown", flown)
	check(flown.rush > 0.5, "The dragon's own speed still rushes (%.2f)" % flown.rush)
