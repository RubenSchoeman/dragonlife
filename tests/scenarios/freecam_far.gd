extends Scenario
## The free camera far from the player's body: the ground under the dragon
## stays solid (it fell through once the camera was ~100 m off, when the
## only colliding terrain viewer followed the camera). The free camera flies
## 400 m off for a few seconds and comes back; the dragon stands where it
## stood the whole time. On the flat test level.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 60.0


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(30.0), "The dragon lands after spawning")
	await wait_seconds(0.5)
	var stood := d.global_position
	var cam := camera()
	var lowest := stood.y
	for i in 8:
		cam.global_position = stood + Vector3(50.0 * (i + 1), 30.0, 0.0)
		await wait_seconds(0.5)
		lowest = minf(lowest, d.global_position.y)
	note("camera_off", cam.global_position.distance_to(stood))
	note("dropped", stood.y - lowest)
	check(world().is_collision_ready(stood), "The ground under the dragon is solid with the camera %.0f m off" % cam.global_position.distance_to(stood))
	check(stood.y - lowest < 0.5, "and it has not sunk (%.2f m)" % (stood.y - lowest))
	main().set_freecam(false)
	await wait_seconds(0.5)
	check(absf(d.global_position.y - stood.y) < 0.5, "Back from the free camera it stands where it stood (%.2f m)" % (d.global_position.y - stood.y))
