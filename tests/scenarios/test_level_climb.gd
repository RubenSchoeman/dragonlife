extends Scenario
## Owner request 2026-12-28 (fix/climb-legs): on the flat test level the
## dragon walks to the climbing wall, grabs it and crawls across with D and
## then A. While it crawls sideways every leg keeps to its own side of the
## body (left legs out to the left, right legs to the right) and swings only
## a little either way of its sprawl; the old crawl swung the legs right
## across under the body. Screenshots: `level`, `side_d_<n>`, `side_a_<n>`,
## `up_<n>` (bursts from behind the dragon, out from the wall).
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const START_STAGE := &"adult"
const LEGS: Array[StringName] = [&"fl", &"fr", &"hl", &"hr"]


func timeout_seconds() -> float:
	return 90.0


var _d: Dragon


func run() -> void:
	_d = dragon()
	var d := _d
	check(world().shape is TestLevelShape, "The world is the test level")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	check(absf(d.global_position.y - TestLevelShape.GROUND) < 1.5,
			"It stands on the flat ground (%.2f m)" % d.global_position.y)
	var trees := main().session.combat.trees
	check(trees.nearest(d.global_position, 80.0).is_empty(), "No trees on the test level")
	if not is_headless():
		var cam := camera()
		cam.global_position = d.global_position + Vector3(14.0, 10.0, 18.0)
		cam.look_at(TestLevelShape.place_of("wall") + Vector3(0.0, 6.0, 0.0))
		await wait_frames(30)
		await screenshot("level")
		_d = dragon()
		d = _d

	# --- To the wall and onto it ----------------------------------------------
	var wall := TestLevelShape.place_of("wall")
	var face_z := wall.z + 3.0  # the wall's south face
	var cap := d._capsule()
	d.teleport(Vector3(0.0, TestLevelShape.GROUND + 0.5, face_z + cap.x + 1.0), 0.0)
	check(await wait_for_landing(10.0), "Standing at the wall's foot")
	d.input.look_yaw = 0.0
	d.input.move = Vector2(0.0, 1.0)
	check(await _wait_mode(DragonMode.CLING, 5.0), "Walking into the wall it grabs on")
	await wait_seconds(1.5)
	d.input.move = Vector2.ZERO
	await wait_seconds(0.5)
	check(d.motion.mode == DragonMode.CLING, "Holding the wall")
	note("held_at", d.global_position)

	# --- Across with D, then A ------------------------------------------------
	for dir: float in [1.0, -1.0]:
		var key := "d" if dir > 0.0 else "a"
		var start := d.global_position
		var stats := await _crawl(Vector2(dir, 0.0), 2.5, "side_%s" % key)
		var moved := d.global_position.x - start.x
		check(d.motion.mode == DragonMode.CLING and moved * dir > 1.0,
				"%s crawls it across the wall (%.1f m)" % [key.to_upper(), moved])
		_check_legs(stats, key.to_upper())
		d.input.move = Vector2.ZERO
		await wait_seconds(0.6)

	# --- Up, for comparison ---------------------------------------------------
	var up_stats := await _crawl(Vector2(0.0, 1.0), 1.5, "up")
	_check_legs(up_stats, "W")
	d.input.move = Vector2.ZERO
	d.input.descend = true
	await wait_physics_frames(2)
	d.input.descend = false
	var player: NetPlayer = main().session.players[multiplayer.get_unique_id()]
	check(player.rejected_moves == 0, "Climbing never trips the move check (%d)" % player.rejected_moves)


## Crawls with `move` for `seconds`, sampling each leg's sideways angle
## every frame; on a display a burst of screenshots from behind. Returns
## leg -> {min, max} of the angle (rad, + = out to the body's right).
func _crawl(move: Vector2, seconds: float, label: String) -> Dictionary:
	var stats := {}
	for leg in LEGS:
		stats[leg] = {"min": INF, "max": -INF}
	var shots := 0
	var cam: FreeFlyCamera = null
	if not is_headless():
		cam = camera()
	var t := 0.0
	var next_shot := 0.6
	while t < seconds:
		_d.input.look_yaw = 0.0
		_d.input.move = move
		await wait_frames(1)
		t += get_process_delta_time()
		if t < 0.5:
			continue  # the crawl gets going
		for leg in LEGS:
			var a := _sideways(leg)
			stats[leg]["min"] = minf(stats[leg]["min"], a)
			stats[leg]["max"] = maxf(stats[leg]["max"], a)
		if cam != null and t >= next_shot and shots < 6:
			cam.global_position = _d.global_position + Vector3(1.5, -4.5, 3.5)
			cam.look_at(_d.global_position)
			await screenshot("%s_%d" % [label, shots])
			shots += 1
			next_shot = t + 0.12
	if cam != null:
		var keep := _d.input.move
		_d = dragon()
		_d.input.move = keep
	note("legs_" + label, stats)
	return stats


## Each leg's sideways angle stays on its own side and near its sprawl.
func _check_legs(stats: Dictionary, key: String) -> void:
	for leg in LEGS:
		var side := 1.0 if leg == &"fr" or leg == &"hr" else -1.0
		var lo := float(stats[leg]["min"]) * side
		var hi := float(stats[leg]["max"]) * side
		var inner := minf(lo, hi)
		check(inner > 0.25, "%s: leg %s stays out on its own side (closest %.2f rad)" % [key, leg, inner])
		check(absf(hi - lo) < 0.9, "%s: leg %s swings a little across, not right under the body (%.2f rad)" % [key, leg, absf(hi - lo)])


## The upper leg's angle out to the side (rad, + = to the body's right).
func _sideways(leg: StringName) -> float:
	if _d.model == null:
		return -0.5 if leg == &"fl" or leg == &"hl" else 0.5
	var q: Quaternion = _d.model.animator.rotations.get(StringName("leg_%s_upper" % leg), Quaternion.IDENTITY)
	var v := q * Vector3.DOWN
	return atan2(v.x, -v.y)


func _wait_mode(mode: int, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if _d.motion.mode == mode:
			return true
		await wait_seconds(0.05)
		t += 0.05
	return _d.motion.mode == mode
