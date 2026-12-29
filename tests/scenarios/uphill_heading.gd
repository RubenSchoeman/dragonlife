extends Scenario
## Owner play-test 2026-12-29 (fix/movement-smoothness): "when running or
## trying to fly uphill the dragon sometimes spin around 180 for a moment
## once every few steps". On the flat test level the dragon runs (sprint)
## and then flies (flap held) up the 30° ramp and the rocky 40° hill, facing
## east up the slope. Every frame it samples the heading and (with a
## display) the drawn body's forward; neither may turn far from up the
## slope, and it never grabs on to the rough ground as if it were a wall.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const START_STAGE := &"adult"
## East, up the slopes (forward = (-sin yaw, 0, -cos yaw)).
const EAST := -PI * 0.5
## The most the heading may stray from up the slope (rad).
const MAX_OFF := 0.6
## The slanted run's heading off east, toward the south (rad).
const SLANT := 0.4


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	for slope: String in ["ramp_30", "hill_40"]:
		for how: String in ["run", "fly"]:
			await _up(d, slope, how, EAST)
	# Up the hill on a slant, so its rocks' faces meet the dragon at an angle
	# (as rough ground does): grabbing one used to turn it to face into it.
	await _up(d, "hill_40", "run", EAST - SLANT, "slant")


## Up the slope from its west foot, heading `heading`.
func _up(d: Dragon, slope: String, how: String, heading: float, label := "") -> void:
	var c := TestLevelShape.place_of(slope)
	var start := Vector3(c.x - 14.0, TestLevelShape.GROUND + 0.5, c.z - 4.0 if label == "slant" else c.z)
	d.input.clear()
	d.teleport(start, heading)
	await wait_for_landing(10.0)
	await wait_seconds(0.3)
	var worst := 0.0
	var flips := 0
	var clings := 0
	var was_off := false
	var log := []
	var t := 0.0
	while t < 5.0:
		d.input.look_yaw = heading
		d.input.look_pitch = 0.25 if how == "fly" else 0.0
		d.input.move = Vector2(0.0, 1.0)
		d.input.sprint = how == "run"
		d.input.flap = how == "fly"
		await wait_frames(1)
		t += get_process_delta_time()
		if d.motion.mode == DragonMode.CLING:
			clings += 1
		var off := absf(angle_difference(d.motion.yaw, heading))
		if d.model != null:
			var f := -(Basis(Vector3.UP, d.motion.yaw) * d.model.animator.pose_basis()).z
			if Vector2(f.x, f.z).length() > 0.2:
				off = maxf(off, absf(angle_difference(atan2(-f.x, -f.z), heading)))
		worst = maxf(worst, off)
		var is_off := off > MAX_OFF
		if is_off and log.size() < 8:
			log.append([snappedf(t, 0.01), DragonMode.NAMES[d.motion.mode], snappedf(off, 0.01), d.global_position.snappedf(0.1)])
		if is_off and not was_off:
			flips += 1
		was_off = is_off
		if d.global_position.x > c.x + 11.0:
			break
	d.input.clear()
	slope = slope + ("_" + label if label != "" else "")
	note("%s_%s" % [slope, how], {"worst": worst, "clings": clings, "end": d.global_position, "off": log})
	var what := "running" if how == "run" else "flying"
	check(d.global_position.x > c.x, "%s up %s it gets past the middle (x %.1f)" % [what.capitalize(), slope, d.global_position.x - c.x])
	check(clings == 0, "%s up %s it never grabs the ground as a wall (%d ticks clinging)" % [what.capitalize(), slope, clings])
	check(flips == 0, "%s up %s the heading never turns round (%d times, worst %.2f rad)" % [what.capitalize(), slope, flips, worst])
