extends Scenario
## Side branch feature/climbing (owner request 2026-12-27): a dragon climbs
## any steep surface. It digs a shaft round itself (`climb pit`), walks into
## the wall and climbs out over the lip; it walks into a forest tree, climbs
## to its top and perches there, then pushes off with flap; it flies into the
## shaft's wall and grabs it from the air. See docs/design/climbing.md.
## Screenshots: `wall`, `top`, `tree`, `wall_down`, `wall_across`,
## `wall_hang`, `wall_side`, `tree_side` (the climbing pose, side branch feature/climb-anims).
const TAGS := ["world"]

const START_STAGE := &"adult"


func timeout_seconds() -> float:
	return 180.0


var _d: Dragon


func run() -> void:
	var d := dragon()  # (each call to dragon() clears its input)
	_d = d
	var s := main().session
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	check(d.climbs, "The player's dragon climbs")
	var start := d.global_position
	var ground := start.y

	# --- Out of a shaft -------------------------------------------------------
	note("pit", DebugConsole.execute("climb pit 10"))
	await wait_seconds(1.0)
	check(await wait_for_landing(10.0), "It drops to the shaft's floor")
	var bottom := d.global_position.y
	note("pit_depth_m", ground - bottom)
	check(ground - bottom > 6.0, "It is well down the shaft (%.1f m)" % (ground - bottom))
	var yaw := d.motion.yaw
	d.input.look_yaw = yaw
	d.input.move = Vector2(0.0, 1.0)
	var grabbed := await _wait_mode(DragonMode.CLING, 6.0)
	check(grabbed, "Walking into the wall it grabs on and climbs")
	var stamina_before := d.vitals.stamina.value
	var t := 0.0
	var shot := false
	while t < 20.0 and not (d.motion.mode == DragonMode.GROUND and d.global_position.y > ground - 1.5):
		if not shot and d.motion.mode == DragonMode.CLING and d.global_position.y > bottom + 3.0:
			shot = true
			# From the shaft's middle, a little below the dragon.
			await _shot("wall", Vector3(start.x, d.global_position.y - 1.0, start.z), Vector3(0.0, 1.5, 0.0))
		await wait_seconds(0.1)
		t += 0.1
	note("climb_out_s", t)
	check(d.motion.mode == DragonMode.GROUND and d.global_position.y > ground - 1.5,
			"It climbs up and over the lip onto the ground above (%.1f s, %.1f m under the top)" % [t, ground - d.global_position.y])
	check(t < 3.0 * (ground - bottom) / d.def.climb_speed, "In one go, not slipping back (%.1f s for %.1f m)" % [t, ground - bottom])
	check(d.vitals.stamina.value < stamina_before or d.vitals.since_spent < 1.0, "Climbing used stamina")
	d.input.move = Vector2.ZERO
	await wait_seconds(0.5)
	await _shot("top", d.global_position + Vector3(0.0, 6.0, 0.0) - d.motion.forward() * 10.0, Vector3.ZERO)

	# --- Up a forest tree (rested first) --------------------------------------
	d.vitals.stamina.value = d.vitals.stamina.max_value
	d.vitals.exhausted = false
	var trunk := _tree_near(start)
	check(not trunk.is_empty(), "A forest tree near the start")
	if not trunk.is_empty():
		var base: Vector3 = trunk["position"]
		var scale := float(trunk["scale"])
		var height := (trunk["def"] as FloraDef).trunk_height * scale
		note("tree_trunk_m", height)
		var away := Vector3(start.x - base.x, 0.0, start.z - base.z)
		away = away.normalized() if away.length() > 0.1 else Vector3(1, 0, 0)
		var cap := d._capsule()
		var at := base + away * (DragonClimb.TRUNK_RADIUS * scale + cap.x + 0.6)
		at.y = world().shape.height_at(at.x, at.z) + 0.5
		var face := atan2(away.x, away.z)  # facing the trunk (-away)
		d.teleport(at, face)
		check(await wait_for_landing(10.0), "Standing at the tree's foot")
		d.input.look_yaw = face
		d.input.move = Vector2(0.0, 1.0)
		var on_trunk := await _wait_mode(DragonMode.CLING, 4.0)
		check(on_trunk, "Walking into the trunk it climbs")
		var tree_high := 0.0
		var modes := {}
		var tt := 0.0
		var span := maxf(height / d.def.climb_speed, 1.0) + 2.0
		while tt < span:
			tree_high = maxf(tree_high, d.global_position.y + cap.y - base.y)
			modes[DragonMode.NAMES[d.motion.mode]] = true
			await wait_seconds(0.1)
			tt += 0.1
		note("tree_climb", {"highest": tree_high, "modes": modes.keys(), "stamina": d.vitals.stamina.value, "exhausted": d.vitals.exhausted})
		var up := d.global_position.y + cap.y - base.y
		check(d.motion.mode == DragonMode.CLING, "Still holding the trunk at the top")
		check(up > height - DragonClimb.PERCH - 1.0 and up < height + 0.5,
				"It perches near the top of the wood (body centre %.1f m up a %.1f m trunk)" % [up, height])
		check(absf(d.motion.velocity.y) < 0.3, "It climbs no higher than the wood")
		var side := Vector3(cos(d.motion.yaw), 0.0, -sin(d.motion.yaw))
		await _shot("tree", d.global_position + Vector3.UP * 3.0 + side * 9.0 - d.motion.forward() * 4.0, Vector3(0.0, 1.0, 0.0))
		await _shot("tree_side", d.global_position + Vector3.UP * 1.5 + side * 7.0, Vector3(0.0, 1.0, 0.0))
		d.input.move = Vector2.ZERO
		d.input.flap = true
		await wait_physics_frames(2)
		check(d.motion.mode == DragonMode.AIR, "Flap pushes it off into the air")
		await wait_seconds(0.5)
		d.input.flap = false
		check(await wait_for_landing(10.0), "It glides down and lands")

	# --- Grabbing from the air ------------------------------------------------
	var pit_mid := Vector3(start.x, (ground + bottom) * 0.5, start.z)
	d.teleport(pit_mid, yaw)
	d.motion.mode = DragonMode.AIR
	d.input.look_yaw = yaw
	d.input.move = Vector2(0.0, 1.0)
	check(await _wait_mode(DragonMode.CLING, 4.0), "Flying into the shaft's wall it grabs on")
	# Crawling down and across (the legs step the way it moves).
	var high := d.global_position
	d.input.move = Vector2(0.0, -1.0)
	await wait_seconds(0.8)
	check(d.motion.mode == DragonMode.CLING and d.global_position.y < high.y - 1.0,
			"S crawls it down the wall (%.1f m)" % (high.y - d.global_position.y))
	await _shot("wall_down", Vector3(start.x, d.global_position.y + 0.5, start.z), Vector3(0.0, 1.0, 0.0))
	var low := d.global_position
	d.input.move = Vector2(1.0, 0.0)
	await wait_seconds(0.8)
	var across := Vector3(d.global_position.x - low.x, 0.0, d.global_position.z - low.z).length()
	check(d.motion.mode == DragonMode.CLING and across > 1.0, "D crawls it across the wall (%.1f m)" % across)
	await _shot("wall_across", Vector3(start.x, d.global_position.y + 1.0, start.z), Vector3(0.0, 1.0, 0.0))
	d.input.move = Vector2.ZERO
	await wait_seconds(0.6)
	await _shot("wall_hang", Vector3(start.x, d.global_position.y - 0.5, start.z), Vector3(0.0, 1.5, 0.0))
	# Side on, along the wall from the shaft's middle.
	var along := Vector3(cos(d.motion.yaw), 0.0, -sin(d.motion.yaw))
	await _shot("wall_side", Vector3(start.x, d.global_position.y + 1.2, start.z) + along * 2.6, Vector3(0.0, 1.2, 0.0))
	d.input.descend = true
	await wait_physics_frames(2)
	check(d.motion.mode != DragonMode.CLING, "Descend lets go")
	d.input.descend = false
	var player: NetPlayer = s.players[multiplayer.get_unique_id()]
	check(player.rejected_moves == 0, "Climbing never trips the move check (%d)" % player.rejected_moves)


func _wait_mode(mode: int, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if _d.motion.mode == mode:
			return true
		await wait_seconds(0.05)
		t += 0.05
	return _d.motion.mode == mode


## The nearest forest tree with a trunk worth climbing.
func _tree_near(from: Vector3) -> Dictionary:
	var trees := main().session.combat.trees
	for ring in range(1, 16):
		for k in 12:
			var a := TAU * k / 12.0
			var p := from + Vector3(cos(a), 0.0, sin(a)) * 20.0 * ring
			p.y = world().shape.height_at(p.x, p.z)
			var t := trees.nearest(p, 15.0)
			if not t.is_empty() and (t["def"] as FloraDef).trunk_height * float(t["scale"]) >= 3.0:
				return t
	return {}


## A screenshot from `from` at the dragon (+ `offset`); then the dragon's
## camera again (the terrain loads round the camera in use) with the same
## keys held (dragon() clears them).
func _shot(label: String, from: Vector3, offset: Vector3) -> void:
	if is_headless():
		return
	var keep := _d.input.move
	var look := _d.input.look_yaw
	var cam := camera()
	cam.global_position = from
	cam.look_at(_d.global_position + offset)
	await wait_frames(3)
	await screenshot(label)
	_d = dragon()
	_d.input.move = keep
	_d.input.look_yaw = look
