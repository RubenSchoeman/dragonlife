extends Scenario
## Phase 14 task 2: the hunt sense. H starts it (the server agrees); with a
## screen, animals within reach glow, one beyond it does not, and a wild
## dragon glows too; after its seconds all go dark; a second press during
## the rest is refused with a HUD line. Screenshot: lit.
## See docs/design/hunting.md.

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var hunting := session.hunting
	var fauna := session.fauna
	check(await wait_for_landing(60.0), "The dragon lands")
	fauna.paused = true
	var deer := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	var at := d.global_position
	var fwd := -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var near: Array[Creature] = []
	for i in 3:
		var p := at + fwd * (12.0 + i * 6.0) + fwd.cross(Vector3.UP) * (i - 1) * 4.0
		p.y = world().shape.height_at(p.x, p.z)
		near.append(fauna.spawn(deer, 1.0, p))
	var far_at := at + fwd * (d.def.hunt_range + 30.0)
	far_at.y = world().shape.height_at(far_at.x, far_at.z)
	var far := fauna.spawn(deer, 1.0, far_at)
	var wild_at := at - fwd * 20.0
	var wild := session.add_npc_dragon(d.species, WildDragonService.NAME, wild_at + Vector3.UP, 0.0, GrowthRules.by_id(&"adult"), NpcDragon.KIND_STILL)
	await wait_seconds(0.5)

	# Press H.
	d.input.hunt = true
	await wait_physics_frames(2)
	d.input.hunt = false
	check(hunting.started_count == 1 and hunting.is_hunting(multiplayer.get_unique_id()), "A press starts the sense on the server")
	check(hunting.local_active(), "and here")
	await wait_seconds(0.6)
	note("status", DebugConsole.execute("hunt status"))
	if not is_headless():
		var lit_near := 0
		for c in near:
			if hunting.lit_animals.has(c.id):
				lit_near += 1
		check(lit_near == near.size(), "The deer within reach glow (%d of %d)" % [lit_near, near.size()])
		check(not hunting.lit_animals.has(far.id), "One beyond reach does not")
		check(hunting.lit_dragons.has(wild.net_id), "A wild dragon in reach glows")
		var v: CreatureView = fauna.layer().views.get(near[0].id)
		check(v != null and v.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.material_overlay == HuntService.animal_material()), "Its parts carry the glow")
		main().dragon_camera.yaw = atan2(-fwd.x, -fwd.z)
		await wait_frames(5)
		await screenshot("lit")
	else:
		note("headless", "no screen: the glow is not drawn, only the sense's timing is checked")

	# A second press while it rests.
	await wait_seconds(d.def.hunt_seconds)
	check(not hunting.local_active() and not hunting.is_hunting(multiplayer.get_unique_id()), "It ends after %.0f s" % d.def.hunt_seconds)
	await wait_frames(3)
	check(hunting.lit_animals.is_empty() and hunting.lit_dragons.is_empty(), "Everything goes dark")
	d.input.hunt = true
	await wait_physics_frames(2)
	d.input.hunt = false
	var said := "\n".join(session.nesting.current_message())
	check(said.contains("need rest") and hunting.started_count == 1, "A press during the rest is refused (%s)" % said)
	check(DebugConsole.execute("hunt").begins_with("Hunt sense"), "The console starts it anyway")
	check(hunting.started_count == 2, "and the server agrees")
