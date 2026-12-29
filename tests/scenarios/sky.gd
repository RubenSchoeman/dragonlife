extends Scenario
## Owner request 2026-12-27: a bigger, more visible sun and moon. The sky
## shader draws them: the moon is opposite the sun give or take its swing
## (phases), both are hidden by an overcast sky. With a renderer: pictures
## of the sun in the afternoon, the moon and stars at night, and the sun
## hidden under a grey sky.
const TAGS := ["visual", "world"]


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	DebugConsole.execute("weather clear now")
	DebugConsole.execute("storm stop")
	var sky := world().sky
	check(sky != null or is_headless(), "There is a sky")
	# The moon is roughly opposite the sun every day, never on top of it.
	for day in 9:
		var m := SkyRig.moon_dir_at(12.0, float(day))
		var to_sun := Vector3(cos(PI * 0.5), sin(PI * 0.5), 0.35).normalized()
		check(m.dot(to_sun) < 0.0, "Day %d: the moon is on the far side of the sky from the sun" % day)
	var full := SkyRig.moon_dir_at(0.0, 0.0)
	var later := SkyRig.moon_dir_at(0.0, SkyRig.MOON_CYCLE_DAYS * 0.25)
	check(full.distance_to(later) > 0.2, "The moon moves against the sun over its cycle (phases)")
	if is_headless():
		return
	var cam := camera()
	# The cumulus would hide them: the sky alone for the first two pictures.
	if world().cloud_layer != null:
		world().cloud_layer.visible = false
	world().clock.set_hour(16.0)
	await wait_seconds(0.5)
	_look_at_sky(cam, sky.to_sun())
	await wait_seconds(0.5)
	await screenshot("sun")
	world().clock.set_hour(23.0)
	await wait_seconds(0.5)
	_look_at_sky(cam, sky.moon_dir())
	await wait_seconds(0.5)
	await screenshot("moon")
	if world().cloud_layer != null:
		world().cloud_layer.visible = true
	DebugConsole.execute("weather overcast now")
	world().clock.set_hour(16.0)
	await wait_seconds(3.0)
	_look_at_sky(cam, sky.to_sun())
	await wait_seconds(0.5)
	await screenshot("sun_overcast")
	DebugConsole.execute("weather clear now")


## Lifts the free camera and turns it to look along `dir`.
func _look_at_sky(cam: Node3D, dir: Vector3) -> void:
	var p := main().dragon.global_position + Vector3.UP * 30.0
	cam.global_position = p
	(cam as FreeFlyCamera).aim_at(p + dir * 100.0 + Vector3.DOWN * 8.0)
