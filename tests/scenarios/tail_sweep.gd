extends AbilityScenario
## Side branch feature/tail-sweep (docs/design/tail_sweep.md), task 2: Z
## sweeps the tail. It hits what is behind and beside the hips (a deer
## behind, a rabbit at the side), not what is in front; it costs stamina,
## has a cooldown, shows an impact and runs on the action bar's tail slot.
## Task 3: what it hits is knocked away from the hips (the deer; an NPC
## dragon behind is shoved back a metre or more).
## Task 4: a sweep on a slope levels a disc round the dragon by cut and fill
## (the server's terrain and the voxels agree; screenshots `slope`,
## `levelled`). Task 5: the nest report's Flatness line gets better.
## Screenshots (renderer only): wind-up, contact, follow-through.


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	var s := session()
	var p := player()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true
	var fwd := d.motion.forward()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var hips := TailRules.hips(d.def, d.global_position, d.motion.yaw)
	var behind := s.fauna.spawn(fauna_def(&"deer"), 1.0, _ground(hips - fwd * 2.5))
	var front := s.fauna.spawn(fauna_def(&"deer"), 1.0, ahead(3.0))
	await wait_physics_frames(3)
	var behind_health := behind.health
	var front_health := front.health
	var stamina := d.vitals.stamina.value
	var shown := s.impacts.shown
	await _side_view()
	await _press(d, true)
	note("tail_1", p.last_tail)
	check(p.last_tail.begins_with("hit 1"), "One sweep hits the one deer behind (%s)" % p.last_tail)
	check(behind.health < behind_health and behind.health > 0.0,
			"The deer behind is hurt, not killed (%.0f of %.0f)" % [behind.health, behind_health])
	check(front.health == front_health, "The deer in front is untouched")
	var knock := behind.effects.knock_velocity()
	var away := Vector3(behind.position.x - hips.x, 0.0, behind.position.z - hips.z).normalized()
	note("deer_knock", knock.length())
	check(knock.length() > d.def.tail_knock * 0.9 and Vector3(knock.x, 0.0, knock.z).normalized().dot(away) > 0.9,
			"The deer is knocked away from the hips (%.1f m/s, %s)" % [knock.length(), knock])
	check(front.effects.knock_velocity() == Vector3.ZERO, "The one in front is not")
	check(d.vitals.stamina.value < stamina, "A sweep costs stamina (%.1f → %.1f)" % [stamina, d.vitals.stamina.value])
	check(d.cooldowns.fraction(ActionCooldowns.TAIL) > 0.0, "The tail slot's cooldown sweep runs")
	await wait_seconds(0.3)
	check(s.impacts.shown > shown, "The blow shows an impact (%d)" % s.impacts.shown)
	if d.model != null:
		check(d.model.animator.tail_side == 1.0, "The first sweep is cocked to the right")

	await _press(d)
	check(p.last_tail == "too fast", "Sweeps have a cooldown (%s)" % p.last_tail)

	# A rabbit at the side: in the arc.
	s.fauna.remove(behind.id)
	var rabbit := s.fauna.spawn(fauna_def(&"rabbit"), 1.0, _ground(TailRules.hips(d.def, d.global_position, d.motion.yaw) + side * 2.5))
	await wait_physics_frames(3)
	await wait_seconds(d.def.tail_cooldown)
	await _press(d)
	note("tail_2", p.last_tail)
	check(p.last_tail.begins_with("hit 1, killed 1"), "A sweep kills the rabbit at the side (%s)" % p.last_tail)
	check(s.fauna.sim.get_creature(rabbit.id) == null, "It is dead")
	check(front.health == front_health, "The deer in front is still untouched")
	if d.model != null:
		check(d.model.animator.tail_side == -1.0, "Sweeps alternate sides")
	note("tails", p.tails)

	# The console sweeps too.
	await wait_seconds(d.def.tail_cooldown)
	var said := DebugConsole.execute("tail")
	check(said.contains("hit 0"), "Console `tail` sweeps (%s)" % said)

	# An NPC dragon behind: hurt and shoved back.
	s.fauna.remove(front.id)
	hips = TailRules.hips(d.def, d.global_position, d.motion.yaw)
	var foe := NpcCommands.spawn_still(s, DragonDef.load_by_id(&"earth"), GrowthRules.adult(GrowthRules.stages()), _ground(hips - fwd * 3.0), d.motion.yaw)
	await wait_seconds(0.5)
	var from_hips := _flat_distance(foe.global_position, hips)
	var foe_health := foe.vitals.health.value
	await wait_seconds(d.def.tail_cooldown)
	await _press(d)
	note("tail_npc", p.last_tail)
	check(p.last_tail.begins_with("hit 1"), "The sweep hits the dragon behind (%s)" % p.last_tail)
	check(foe.vitals.health.value < foe_health, "It is hurt (%.0f → %.0f)" % [foe_health, foe.vitals.health.value])
	await wait_seconds(0.5)
	var moved := _flat_distance(foe.global_position, hips) - from_hips
	note("npc_knocked_m", moved)
	check(moved > 0.8, "It is shoved back (%.2f m)" % moved)
	DebugConsole.execute("npc clear")
	await _level_a_slope(d, p)
	s.fauna.paused = false


## Goes to a slope near by, sweeps there and checks the ground round it is
## flat at its feet.
func _level_a_slope(d: Dragon, p: NetPlayer) -> void:
	var w := world()
	var spot := Vector2.INF
	var from := Vector2(d.global_position.x, d.global_position.z)
	for ring in range(1, 40):
		for k in 12:
			var q := from + Vector2.from_angle(TAU * k / 12.0) * ring * 8.0
			var rise := absf(w.shape.height_at(q.x + 3.0, q.y) - w.shape.height_at(q.x - 3.0, q.y))
			if rise > 1.5 and rise < 3.5 and w.shape.height_at(q.x, q.y) > TerrainShape.SEA_LEVEL + 2.0:
				spot = q
				break
		if spot != Vector2.INF:
			break
	check(spot != Vector2.INF, "A slope near by")
	if spot == Vector2.INF:
		return
	# Onto the ground there (a `tp` from 30 m up glides off down the slope).
	main().session.teleport_player(p.peer_id, Vector3(spot.x, w.shape.height_at(spot.x, spot.y) + 3.0, spot.y))
	var h := await wait_for_ground(spot.x, spot.y)
	main().session.teleport_player(p.peer_id, Vector3(spot.x, h + 0.3, spot.y))
	check(await wait_for_landing(30.0), "It stands on the slope")
	await wait_seconds(1.0)
	var feet := d.global_position
	var r := TailRules.level_radius(d.def)
	var before := _spread(feet, r * 0.6)
	note("slope_spread_before", before)
	check(before > 0.8, "The ground round it is uneven (%.2f m)" % before)
	var nest_def := NestDef.of(d.species.id)
	var flat_before := _flatness_line(nest_def, d, feet)
	note("nest_flatness_before", flat_before)
	await _side_view()
	await screenshot("slope")
	var levels := p.levels
	await wait_seconds(d.def.tail_cooldown)
	var waited := d.waiting_ticks
	await _press(d)
	await wait_seconds(0.5)
	note("level_wait_ticks", d.waiting_ticks - waited)
	note("tail_slope", p.last_tail)
	check(p.levels == levels + 1 and p.last_tail.ends_with("levelled"), "A sweep on the ground levels (%s)" % p.last_tail)
	var log := w.edits.edit_log
	var op := log.ops[log.size() - 1]
	check(op.kind == DigOp.Kind.LEVEL and absf(op.radius - r) < 0.11, "A level op of %.1f m is in the log" % r)
	var after := _spread(feet, r * 0.6)
	note("slope_spread_after", after)
	check(after < 0.3, "It is flat now (%.2f m)" % after)
	await wait_physics_frames(3)
	var flat_voxels := true
	for dir: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var at := op.center + Vector3(dir.x, 0, dir.y) * r * 0.6
		flat_voxels = flat_voxels and w.voxel_sdf(at + Vector3.UP * 1.2) > 0.0 and w.voxel_sdf(at + Vector3.DOWN * 1.2) < 0.0
	check(flat_voxels, "The voxels are levelled too (applied here: %d writes)" % w.edits.level_writes)
	check(w.edits.edit_log.pending_count == 0, "Nothing waits")
	var flat_after := _flatness_line(nest_def, d, feet)
	note("nest_flatness_after", flat_after)
	check(float(flat_after["score"]) == 1.0 and float(flat_after["score"]) >= float(flat_before["score"]) and String(flat_after["text"]).begins_with("flat"),
			"The nest report's Flatness gets better (%s → %s)" % [flat_before["text"], flat_after["text"]])
	await wait_seconds(0.5)
	await screenshot("levelled")
	# In the air a sweep does not level.
	d.input.flap = true
	await wait_seconds(1.0)
	await wait_seconds(maxf(d.def.tail_cooldown - 1.0, 0.0))
	await _press(d)
	d.input.flap = false
	check(not p.last_tail.ends_with("levelled") and d.motion.mode == DragonMode.AIR,
			"A sweep in the air does not level (%s, %s)" % [p.last_tail, DragonMode.NAMES[d.motion.mode]])
	await wait_for_landing(20.0)


## The Flatness line of the nest report for `d`'s species at `feet`.
func _flatness_line(def: NestDef, d: Dragon, feet: Vector3) -> Dictionary:
	for line in NestRules.report(def, d.species, main().session.nesting.survey(def, feet)):
		if line["name"] == "Flatness":
			return line
	return {"score": -1.0, "text": "no line"}


## Highest minus lowest floor (the server's terrain) at the dragon's feet
## and four points `out` m round it.
func _spread(feet: Vector3, out: float) -> float:
	var sdf := func(q: Vector3) -> float: return world().terrain_sdf(q)
	var lo := INF
	var hi := -INF
	for off: Vector2 in [Vector2.ZERO, Vector2(out, 0), Vector2(-out, 0), Vector2(0, out), Vector2(0, -out)]:
		var y := NestSurvey.floor_height(sdf, feet + Vector3(off.x, 0.0, off.y))
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return hi - lo


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z) + 0.2, at.z)


func _side_view() -> void:
	if is_headless():
		return
	main().dragon_camera.yaw = dragon().motion.yaw + PI * 0.5
	main().dragon_camera.pitch = -0.25
	main().dragon_camera.distance = 9.0
	await wait_seconds(0.4)


## Presses Z. `shots`: screenshots in the wind-up, at contact and in the
## follow-through (renderer only).
func _press(d: Dragon, shots: bool = false) -> void:
	d.input.tail = false
	await wait_physics_frames(2)
	d.input.tail = true
	if shots and not is_headless():
		await wait_seconds(AttackPose.TAIL_WIND)
		await screenshot("tail_windup")
		await wait_seconds(AttackPose.TAIL_CONTACT - AttackPose.TAIL_WIND)
		await screenshot("tail_contact")
		await wait_seconds(0.1)
		await screenshot("tail_through")
	await wait_physics_frames(3)
	d.input.tail = false
	await wait_physics_frames(2)
