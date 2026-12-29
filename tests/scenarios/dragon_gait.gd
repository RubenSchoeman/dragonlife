extends Scenario
## Owner request 2026-11-26: the dragon walks and runs like a cat
## (DragonGait). Walks, then gallops, staying on the ground at its speeds;
## with a renderer, photographs each gait from the side across one stride
## (`walk_0..5`, `run_0..5`).
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const SHOTS := 6


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var w := world()
	check(await wait_for_landing(), "The dragon should land on its feet after spawning")
	await wait_physics_frames(30)
	var heading := _open_heading(d.global_position)
	note("heading", heading)
	d.input.look_yaw = heading

	d.input.move = Vector2(0.0, 1.0)
	await wait_seconds(4.5)
	var walk := d.motion.horizontal_speed()
	note("walk_speed", walk)
	check(absf(walk - d.def.walk_speed) < 0.6, "It should walk at its walking speed (got %.1f)" % walk)
	check(d.motion.mode == DragonMode.GROUND, "Walking should stay on the ground")
	if d.model != null:
		check(d.model.animator.run_amount() < 0.05, "Walking should not be a gallop")
		await _photograph(d, "walk")

	d.input.sprint = true
	await wait_seconds(2.5)
	var run_speed := d.motion.horizontal_speed()
	note("run_speed", run_speed)
	check(run_speed > d.def.walk_speed + 2.0, "Sprinting should run well above walking speed (got %.1f)" % run_speed)
	check(d.motion.mode == DragonMode.GROUND, "Galloping should stay on the ground")
	var here := d.global_position
	check(absf(here.y - w.loaded_ground_height(here.x, here.z)) < 0.8, "It should follow the ground while galloping")
	if d.model != null:
		note("run_amount", d.model.animator.run_amount())
		check(d.model.animator.run_amount() > 0.7, "Sprinting should be a gallop (got %.2f)" % d.model.animator.run_amount())
		await _photograph(d, "run")
	d.input.clear()
	await wait_physics_frames(60)


## Screenshots from the dragon's side, spread over one stride.
func _photograph(d: Dragon, gait: String) -> void:
	if is_headless():
		return
	var anim := d.model.animator
	var rate := DragonGait.stride_rate(d.motion.horizontal_speed(), d.def.leg_length, anim.run_amount())
	var gap := 1.0 / maxf(rate, 0.1) / SHOTS
	var cam := main().dragon_camera
	for i in SHOTS:
		# The orbit camera turned to the dragon's side (the free camera would
		# take the controls from the scenario's dragon).
		cam.look_from_behind(d.motion.yaw + PI * 0.5)
		cam.pitch = -0.22
		await wait_frames(2)
		await screenshot("%s_%d" % [gait, i])
		note("%s_%d_phase" % [gait, i], anim.walk_phase())
		await wait_seconds(gap)


## The heading with the flattest dry land for the next 70 m and nothing
## standing in the way (the test level's blocks; from the terrain formula,
## so it need not be loaded yet).
func _open_heading(from: Vector3) -> float:
	var w := world()
	var shape := w.shape
	var best := 0.0
	var best_bump := INF
	for k in 24:
		var yaw := TAU * k / 24.0
		var dir := Vector2(-sin(yaw), -cos(yaw))
		var lo := INF
		var hi := -INF
		for step in range(0, 15):
			var at := Vector2(from.x, from.z) + dir * 5.0 * step
			var h := shape.height_at(at.x, at.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			if w.terrain_sdf(Vector3(at.x, h + 4.0, at.y)) < 2.5:
				hi = INF  # a block in the way
		if lo < TerrainShape.SEA_LEVEL + 1.5:
			continue
		if is_finite(hi) and hi - lo < best_bump:
			best_bump = hi - lo
			best = yaw
	return best
