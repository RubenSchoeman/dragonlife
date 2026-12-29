extends AbilityScenario
## Phase 9 task 6: dragon parts. A dead dragon holds horns, claws and
## scales; a bite at its head tears a horn off into the mouth, at a foot a
## claw, at the flank a scale; the body's count goes down. A part is
## carried, dropped, picked up again, cannot be eaten and does not rot; a
## body with nothing left gives nothing. Bodies and parts come back from a
## save. Screenshots: whole, stripped, horn (carried), closeup (a whole and
## a stripped body from above), loose (the three parts).
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var s := session()
	var p := player()
	var items := world().items
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true
	var earth := DragonDef.load_by_id(&"earth")
	var whole := PartRules.whole(earth)
	check(whole == {&"horn": 2, &"claw": 4, &"scale": 6}, "An earth dragon holds 2 horns, 4 claws, 6 scales (%s)" % [whole])

	# The console's body, and a bite where the dragon stands.
	var said := DebugConsole.execute("dragoncorpse earth")
	var body := _body(items)
	check(body != null and body.parts == whole, "A dead dragon holds its parts (%s)" % said)
	if body == null:
		return
	note("parts_command", DebugConsole.execute("parts"))
	await _look(d, 0.9)
	await screenshot("whole")
	var torn := await _bite(d, p)
	var held := items.carried_by(d.net_id)
	check(torn.begins_with("tore off earth") and held != null and held.is_part() and held.part_of == &"earth", "A bite at the body tears a part off into the mouth (%s)" % torn)
	check(PartRules.count(body.parts) == 11 and p.parts_torn == 1, "The body holds one less (%d)" % PartRules.count(body.parts))
	check(items.items.has(body.id) and body.carried_by == 0, "The body itself stays where it is")
	if held == null:
		return
	check(held.mass() < 10.0 and d.motion.load < 0.2, "A part is light (%.1f kg)" % held.mass())
	await wait_seconds(0.8)
	check(held.carried_by == d.net_id and held.position.distance_to(d.carry_point()) < 0.5, "It stays in the mouth while the bite is held")
	d.input.bite = false
	await wait_physics_frames(3)
	await wait_for_falls()
	check(held.carried_by == 0 and absf(held.position.y - world().shape.height_at(held.position.x, held.position.z)) < 1.0, "Let go, it lies on the ground")
	# On the flat test level it lands right between the teeth and the body, and a
	# dot on it is on the body too: lay it beside the mouth (the body still in reach).
	var beside := d.mouth() + Vector3(cos(d.motion.yaw), 0.0, -sin(d.motion.yaw)) * 1.5
	held.position = Vector3(beside.x, world().shape.height_at(beside.x, beside.z), beside.z)
	held.version += 1
	aim_dot_at(held.position)
	torn = await _bite(d, p)
	check(torn == "picked up earth %s" % held.part and held.carried_by == d.net_id and PartRules.count(body.parts) == 11,
			"The next bite picks the loose part up, it tears nothing (%s)" % torn)
	d.input.bite = false
	await wait_physics_frames(3)
	s.remove_food(body.id)
	s.remove_food(held.id)

	# A part alone: not food, does not rot.
	said = DebugConsole.execute("part horn ice 0.5")
	var horn := items.nearest(d.mouth(), 3.0, FoodItems.PARTS)
	check(horn != null and horn.part == &"horn" and horn.part_of == &"ice", "`part horn ice 0.5` puts a horn down (%s)" % said)
	DebugConsole.execute("setvital food 10")
	var food0 := d.vitals.food.value
	d.input.eat = true
	await wait_seconds(0.6)
	d.input.eat = false
	check(not p.last_feed.begins_with("food") and d.vitals.food.value <= food0, "A part cannot be eaten (%s)" % p.last_feed)
	check(s.fauna.rot_items() == 0 and items.items.has(horn.id) and not horn.is_rotten(world().clock.seconds + 1e7), "and it does not rot")
	s.remove_food(horn.id)

	# Where the mouth is decides the part.
	for shape: StringName in [&"horn", &"claw", &"scale"]:
		body = _body_with(d, s, earth, shape)
		await wait_physics_frames(2)
		torn = await _bite(d, p)
		held = items.carried_by(d.net_id)
		check(torn == "tore off earth %s" % shape and held != null and held.part == shape, "Teeth at the %s place tear off a %s (%s)" % [shape, shape, torn])
		check(int(body.parts[shape]) == int(whole[shape]) - 1, "...and the body has one %s less" % shape)
		if shape == &"horn" and held != null:
			await _look(d, 2.4)
			await screenshot("horn")
		await _clear(d, s, held)
		s.remove_food(body.id)

	# Both horns gone: the head gives the next nearest kind. Then all of it.
	body = _body_with(d, s, earth, &"horn")
	var kinds := {}
	for i in 12:
		await wait_physics_frames(2)
		torn = await _bite(d, p)
		held = items.carried_by(d.net_id)
		if held == null:
			break
		kinds[held.part] = int(kinds.get(held.part, 0)) + 1
		if i == 1:
			check(int(kinds.get(&"horn", 0)) == 2 and not body.parts.is_empty() and int(body.parts[&"horn"]) == 0, "Two bites at the head take both horns (%s)" % [kinds])
		await _clear(d, s, held)
	check(kinds == whole and PartRules.count(body.parts) == 0, "Twelve bites strip the body: %s" % [kinds])
	await wait_frames(3)
	await _look(d, 0.9)
	await screenshot("stripped")
	torn = await _bite(d, p)
	check(torn == "too heavy" and items.carried_by(d.net_id) == null, "A stripped adult's body gives nothing and is too heavy to carry (%s)" % torn)
	d.input.bite = false
	check(body.left == 1.0, "Its meat is untouched")
	note("parts_after", DebugConsole.execute("parts"))

	# A save keeps bodies and parts.
	var loose := s.make_part(PartDef.load_by_id(&"scale"), earth, d.mouth() + Vector3(4.0, 0.0, 0.0), 0.8, 1.0)
	body.parts = {&"claw": 3}
	var again_body := FoodItem.from_dict(JSON.parse_string(JSON.stringify(body.to_dict())))
	var again_loose := FoodItem.from_dict(JSON.parse_string(JSON.stringify(loose.to_dict())))
	check(again_body != null and again_body.parts == {&"claw": 3} and again_body.dragon_type == &"earth", "A saved body keeps what it still holds")
	check(again_loose != null and again_loose.part == &"scale" and again_loose.part_of == &"earth" and again_loose.position.distance_to(loose.position) < 0.01,
			"A saved part comes back where it lay")


	# Close up: a whole body, a stripped one, and the three parts between.
	if not is_headless():
		s.remove_food(body.id)
		s.remove_food(loose.id)
		var mid := d.global_position + Vector3(14.0, 0.0, 0.0)
		for i in 2:
			var at := mid + Vector3(0.0, 0.0, -4.5 + 9.0 * i)
			at.y = world().shape.height_at(at.x, at.z)
			var shown := s.make_dragon_corpse(earth, at, PI * 0.5)
			if i == 1:
				shown.parts = {}
		var ids := ContentRegistry.ids("parts")
		for i in ids.size():
			var at := mid + Vector3(-1.5 + 1.5 * i, 0.0, 0.5)
			at.y = world().shape.height_at(at.x, at.z)
			s.make_part(PartDef.load_by_id(StringName(ids[i])), earth, at, 1.0, 0.4)
		mid.y = world().shape.height_at(mid.x, mid.z)
		var cam := camera()
		cam.global_position = mid + Vector3(-1.0, 11.0, 5.0)
		cam.look_at(mid + Vector3(-1.0, 0.5, 0.0))
		cam.sync_look()
		await wait_seconds(1.0)
		await screenshot("closeup")
		cam.global_position = mid + Vector3(0.0, 1.3, -1.6)
		cam.look_at(mid + Vector3(0.0, 0.2, 0.5))
		cam.sync_look()
		await wait_seconds(0.5)
		await screenshot("loose")


## The dead dragon in the world (there is one at a time).
func _body(items: FoodItems) -> FoodItem:
	for item: FoodItem in items.items.values():
		if item.dragon_type != &"":
			return item
	return null


## A whole dead dragon placed so that its first `shape` place is at the
## player's teeth.
func _body_with(d: Dragon, s: Session, def: DragonDef, shape: StringName) -> FoodItem:
	var yaw := d.motion.yaw + PI * 0.5
	var mouth := d.mouth()
	var offset := PartRules.world_point(def, PartRules.places(def, shape)[0], Vector3.ZERO, yaw, 1.0)
	var at := mouth - offset
	at.y = world().shape.height_at(at.x, at.z)
	return s.make_dragon_corpse(def, at, yaw)


## One bite, held (a held bite keeps what it takes in the mouth).
func _bite(d: Dragon, p: NetPlayer) -> String:
	var before := p.bites
	d.input.bite = true
	var deadline := game_msec() + 3000
	while p.bites == before and game_msec() < deadline:
		await get_tree().physics_frame
	await wait_physics_frames(2)
	return p.last_bite


## Lets go of what is in the mouth and takes it out of the world.
func _clear(d: Dragon, s: Session, held: FoodItem) -> void:
	d.input.bite = false
	await wait_physics_frames(3)
	if held != null:
		s.remove_food(held.id)
	await wait_seconds(0.45)


func _look(d: Dragon, turn: float) -> void:
	if is_headless():
		return
	main().dragon_camera.yaw = d.motion.yaw + turn
	await wait_frames(20)
