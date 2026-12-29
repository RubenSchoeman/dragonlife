extends Scenario
## Phase 30 task 5: a human climbs an ancient tree. At the foot it walks into
## the trunk and holds on (CLING), climbs at the tree's slow pace and lets go
## with a jump. Put on the trunk just under the crown floor, it climbs out
## along the floor's underside, over its edge, and stands on the crown.
## See docs/design/ancient_trees.md, decision 10.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const BODY := "human"


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var w := world()
	var h := body() as HumanBody
	check(h != null, "The player plays a human")
	if h == null:
		return
	var site := w.ancient_trees().nearest(h.global_position, WorldCommands.TREE_LOOK)
	check(site != null, "An ancient tree near")
	if site == null:
		return
	note("site", "%s %s" % [site.id, site.def.id])

	# At the foot: walk into the trunk.
	DebugConsole.execute("tptree %s foot" % site.id)
	await _until(func() -> bool: return w.tree_layer.is_in(site.id), 90.0)
	check(await _wait_grounded(h, 40.0), "It stands at the foot")
	_face_trunk(h, site)
	h.input.move = Vector2(0.0, 1.0)
	check(await _until(func() -> bool: return h.motion.mode == DragonMode.CLING, 25.0), "Walking into the trunk it holds on (%s)" % DragonMode.NAMES[h.motion.mode])
	var y0 := h.global_position.y
	await wait_seconds(10.0)
	var rate := (h.global_position.y - y0) / 10.0
	note("climb_rate", rate)
	check(h.motion.mode == DragonMode.CLING, "still climbing")
	check(rate > site.def.climb_speed * 0.6 and rate < site.def.climb_speed * 1.3, "slowly, at about the tree's pace (%.2f m/s)" % rate)
	h.input.move = Vector2.ZERO
	await wait_seconds(1.0)
	var y1 := h.global_position.y
	await wait_seconds(2.0)
	check(absf(h.global_position.y - y1) < 0.2, "Hangs on with no key held")
	h.input.flap = true
	await wait_physics_frames(3)
	h.input.flap = false
	check(h.motion.mode == DragonMode.AIR, "A jump lets go")
	check(await _wait_grounded(h, 20.0), "and it falls to the ground")

	# Just under the crotch: up, through the wood round the fork, onto the
	# crown floor. Between two main limbs, under where they leave the trunk.
	var below := site.shape.crotch_bottom() - 6.0
	var a := AncientTreeShape.TURN + 0.5 * TAU / site.def.limbs
	var dir := Vector3(cos(a), 0.0, sin(a))
	var r := 0.0
	while site.shape.sdf(dir * r + Vector3.UP * below) < 0.0:
		r += 0.25
	main().session.teleport_local(site.to_world(dir * (r + h.def.radius + 0.1) + Vector3.UP * (below - h.def.height * 0.5)))
	await wait_physics_frames(2)
	_face_trunk(h, site)
	h.input.move = Vector2(0.0, 1.0)
	check(await _until(func() -> bool: return h.motion.mode == DragonMode.CLING, 5.0), "It holds on under the crown")
	var crown := site.crown_point()
	var path: Array = []
	var on_top := await _until(func() -> bool:
		if Engine.get_physics_frames() % 120 == 0:
			path.append("%s %.1f %.1f" % [DragonMode.NAMES[h.motion.mode], site.flat_distance(h.global_position), h.global_position.y - site.foot.y])
		return h.motion.mode == DragonMode.GROUND and h.global_position.y > crown.y - 1.5, 150.0)
	h.input.move = Vector2.ZERO
	note("path", path)
	note("top", {"y": h.global_position.y, "crown_y": crown.y, "mode": DragonMode.NAMES[h.motion.mode], "in_crown": site.in_crown(h.global_position)})
	check(on_top, "It climbs out and over the edge and stands on the crown floor (y %.1f, floor %.1f)" % [h.global_position.y, crown.y])
	check(site.in_crown(h.global_position + Vector3.UP * 0.5) or site.flat_distance(h.global_position) < site.def.floor_radius + 6.0, "up in the crown")

	# All the way from the foot, past the side limbs, at 10 times the pace.
	var speed := site.def.climb_speed
	site.def.climb_speed = speed * 10.0
	DebugConsole.execute("tptree %s foot" % site.id)
	await wait_physics_frames(5)
	check(await _wait_grounded(h, 40.0), "Back at the foot")
	_face_trunk(h, site)
	h.input.move = Vector2(0.0, 1.0)
	var low: Array = []
	var whole := await _until(func() -> bool:
		if Engine.get_physics_frames() % 120 == 0:
			low.append("%s %.1f %.1f" % [DragonMode.NAMES[h.motion.mode], site.flat_distance(h.global_position), h.global_position.y - site.foot.y])
			_face_trunk(h, site)
		return h.motion.mode == DragonMode.GROUND and h.global_position.y > crown.y - 1.5, 90.0)
	h.input.move = Vector2.ZERO
	site.def.climb_speed = speed
	note("whole_climb", low)
	check(whole, "From the foot it climbs past the side limbs to the crown floor (y %.1f over the foot)" % (h.global_position.y - site.foot.y))

	if not is_headless():
		var cam := camera()
		cam.global_position = h.global_position + Vector3(-10.0, 4.0, -8.0)
		cam.aim_at(h.global_position)
		await wait_seconds(1.0)


func _face_trunk(h: HumanBody, site: AncientTreeSite) -> void:
	var to := Vector3(site.foot.x - h.global_position.x, 0.0, site.foot.z - h.global_position.z)
	h.input.look_yaw = atan2(-to.x, -to.z)


func _wait_grounded(h: HumanBody, timeout: float) -> bool:
	var deadline := game_msec() + int(timeout * 1000.0)
	while game_msec() < deadline:
		await get_tree().physics_frame
		if h.is_grounded() and absf(h.motion.velocity.y) < 0.01:
			return true
	return false


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()
