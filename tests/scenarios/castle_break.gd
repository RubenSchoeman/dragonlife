extends AbilityScenario
## Phase 20 task 1: breaking castle walls. An adult earth dragon in the
## nearest castle's courtyard claws a wall piece with an archer on top until
## it breaks: it turns to rubble, the archer falls onto the heap and is
## hurt. Rock spit breaks a second piece in a few shots; fire breath wears a
## third. The dragon then lands on the rubble, not the old wall top.
## See docs/design/castles.md, "Phase 20 addendum".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const DRAGON_TYPE := &"earth"
## Outward normal of each side in the castle's frame (CastleSegment.side).
const NORMALS: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var w := world()
	var d := dragon()
	var walls := session().castle_walls
	var fauna := session().fauna
	DebugConsole.execute("grow adult")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var site := w.castle_sites().nearest(d.global_position, CastleCommands.LOOK)
	check(site != null, "A castle nearby")
	if site == null:
		return
	note("site", site.describe())
	var l := site.layout()
	# Wall pieces on the two sides beside the gate (the back wall has the keep near).
	var pieces: Array[CastleSegment] = []
	for seg in l.of_kind(&"wall"):
		if seg.side != l.gate_side and seg.side != (l.gate_side + 2) % 4:
			pieces.append(seg)
	check(pieces.size() >= 3, "Three wall pieces to break (%d)" % pieces.size())
	if pieces.size() < 3:
		return
	DebugConsole.execute("tpcastle %s yard" % site.id)
	await wait_seconds(0.5)
	await wait_for_landing(20.0)
	fauna.paused = true

	# 1. Claws, with an archer on the wall.
	var seg := pieces[0]
	await _face(site, seg, 1.2)
	var top := site.transform() * seg.top_middle()
	var archer := fauna.spawn(HumanDef.by_id(&"archer"), 1.0, top, 0, 0.0)
	archer.position = top
	archer.castle = site.id
	var full := archer.health
	var strikes := 0
	while not site.is_broken(seg.index) and strikes < 80:
		d.vitals.stamina.fill()
		await _press_claw(d)
		await wait_seconds(d.def.claw_cooldown)
		strikes += 1
	note("claw_strikes", strikes)
	note("last_claw", player().last_claw)
	check(site.is_broken(seg.index), "Claws break the wall piece (%d strikes)" % strikes)
	var expected := ceili(seg.health / (d.def.claw_damage * site.def.claw_ratio))
	check(absi(strikes - expected) <= 3, "in about %d strikes (%d)" % [expected, strikes])
	var view := w.castle_layer.view_of(site.id)
	check(view != null and view.broken.has(seg.index), "The castle's shape is rebuilt with rubble")
	var rubble_y := CastleGround.stand(site, top.x, top.z, w.shape.height_at(top.x, top.z))
	note("wall_top_y", top.y)
	note("rubble_y", rubble_y)
	check(rubble_y < top.y - 3.0, "Rubble is lower than the wall (%.1f < %.1f)" % [rubble_y, top.y])
	var alive := fauna.sim.get_creature(archer.id) != null
	note("archer_health", archer.health if alive else 0.0)
	check(int(walls.stats["fell"]) >= 1, "The archer fell (%s)" % [walls.stats])
	check(not alive or absf(archer.position.y - rubble_y) < 0.3, "onto the rubble (%.1f)" % archer.position.y)
	check(not alive or archer.health < full, "and is hurt (%.0f of %.0f)" % [archer.health, full])
	if alive:
		fauna.remove(archer.id)
	if not is_headless():
		main().dragon_camera.yaw = d.motion.yaw + PI * 0.75
		await wait_seconds(1.0)

	# 2. Rock spit.
	var seg2 := pieces[1]
	await _face(site, seg2, 8.0)
	var shots := 0
	while not site.is_broken(seg2.index) and shots < 20:
		d.vitals.energy.fill()
		aim_at(site.transform() * (seg2.bounds.get_center() - Vector3.UP * seg2.bounds.size.y * 0.2))
		await _shoot()
		await wait_seconds(d.ability.cooldown)
		shots += 1
	note("spit_shots", shots)
	check(site.is_broken(seg2.index), "Rock spit breaks a wall piece (%d shots)" % shots)
	check(shots <= ceili(seg2.health / (d.ability.damage * d.ability.stone_ratio)) + 2, "in a few shots")
	check(int(session().abilities.stats.get("craters", 0)) == 0, "Rocks on stone dig no craters")

	# 3. Fire breath wears a wall down.
	var seg3 := pieces[2]
	DebugConsole.execute("ability fire_breath")
	await _face(site, seg3, 6.0)
	aim_at(site.transform() * seg3.bounds.get_center())
	d.vitals.energy.fill()
	var ws := walls.walls_of(site)
	await breathe(3.0)
	var lost := seg3.health - ws.health_of(seg3)
	note("breath_3s", lost)
	var ab := AbilityDef.load_by_id(&"fire_breath")
	check(lost > ab.damage_per_second * ab.stone_ratio * 3.0 * 0.6, "3 s of fire wears the wall (%.0f)" % lost)
	note("walls", DebugConsole.execute("castle walls"))

	# 4. The dragon lands on the rubble.
	var heap := site.transform() * seg.top_middle()
	d.global_position = Vector3(heap.x, rubble_y + 1.5, heap.z)
	d.motion.velocity = Vector3.ZERO
	check(await wait_for_landing(15.0), "Lands on the rubble")
	note("landed_y", d.global_position.y)
	check(d.global_position.y < top.y - 2.0 and d.global_position.y > rubble_y - 1.0,
			"on the heap, below the old wall top (%.1f; heap %.1f, wall %.1f)" % [d.global_position.y, rubble_y, top.y])

	# 5. Saved and loaded (castles.json): the rubble and the worn wall come back.
	var castles := fauna.garrisons.to_save() if fauna.garrisons != null else {}
	walls.add_to_save(castles)
	var text := JSON.stringify(castles)
	note("castles_json", text)
	var worn := ws.health_of(seg3)
	site.broken = {}
	walls.walls.erase(site.id)
	walls.from_save(JSON.parse_string(text))
	check(site.is_broken(seg.index) and site.is_broken(seg2.index), "After a load the broken pieces are rubble")
	check(absf(walls.walls_of(site).health_of(seg3) - worn) < 0.01, "and the burnt one keeps its wear (%.0f)" % worn)
	await wait_physics_frames(2)
	check(view.broken.has(seg.index), "The castle's shape has the rubble again")
	fauna.paused = false


## Puts the dragon in the courtyard `gap` m from `seg`'s inner face, facing it.
func _face(site: CastleSite, seg: CastleSegment, gap: float) -> void:
	var d := dragon()
	var n := NORMALS[seg.side]
	var c := seg.bounds.get_center()
	var half := absf(n.dot(seg.bounds.size)) * 0.5
	var local := Vector3(c.x, 0.0, c.z) - n * (half + gap)
	var at := site.transform() * local
	var dir := site.transform().basis * n
	d.global_position = at + Vector3.UP * 0.3
	d.motion.velocity = Vector3.ZERO
	d.motion.yaw = atan2(-dir.x, -dir.z)
	d.rotation.y = d.motion.yaw
	d.input.look_yaw = d.motion.yaw
	d.input.look_pitch = 0.0
	await wait_for_landing(10.0)
	d.motion.yaw = atan2(-dir.x, -dir.z)


func _press_claw(d: Dragon) -> void:
	d.input.claw = false
	await wait_physics_frames(1)
	d.input.claw = true
	await wait_physics_frames(2)
	d.input.claw = false


func _shoot() -> void:
	var d := dragon()
	var abilities := session().abilities
	var landings := abilities.landings
	var hits := int(abilities.stats.get("stone_hits", 0))
	d.input.ability = true
	await wait_physics_frames(2)
	d.input.ability = false
	var waited := 0.0
	while abilities.landings == landings and int(abilities.stats.get("stone_hits", 0)) == hits and not abilities.projectiles.is_empty() and waited < 6.0:
		await wait_physics_frames(6)
		waited += 0.1
	await wait_physics_frames(2)
