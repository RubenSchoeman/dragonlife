extends Scenario
## Phase 6: Mouse 1 bites (a rabbit dies and is carried), grips a living
## deer until it dies, carries the corpse in flight (a heavy load climbs
## slower), drops it on release; with nothing to bite it grabs a tree and climbs it (docs/design/climbing.md).
const TAGS := ["world"]


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	fauna.paused = true
	var start := d.global_position

	# A rabbit at the mouth: one bite kills it, and the held key carries it.
	var rabbit := fauna.spawn(ContentRegistry.get_def("fauna", &"rabbit"), 1.0, d.mouth())
	await _press_bite(d)
	note("bite_rabbit", player.last_bite)
	check(player.last_bite == "killed rabbit, carrying it", "One bite kills a rabbit and picks it up (%s)" % player.last_bite)
	check(fauna.sim.get_creature(rabbit.id) == null, "The rabbit is dead")
	var corpse := w_items().carried_by(d.net_id)
	check(corpse != null and corpse.fauna == &"rabbit", "The dragon carries the rabbit's corpse")
	d.input.bite = false
	await wait_physics_frames(3)
	check(corpse != null and corpse.carried_by == 0, "Letting go drops it")
	if corpse != null:
		var ground := world().shape.height_at(corpse.position.x, corpse.position.z)
		check(absf(corpse.position.y - ground) < 1.0, "It lies on the ground (%.1f vs %.1f)" % [corpse.position.y, ground])
	check(player.carried_item == 0, "Nothing carried after dropping")

	# Bite with nothing in reach.
	await wait_seconds(0.5)
	if corpse != null:
		session.remove_food(corpse.id)
	await _press_bite(d)
	d.input.bite = false
	check(player.last_bite == "nothing", "A bite at nothing bites nothing (%s)" % player.last_bite)

	# A deer is too strong to kill in one bite: held until the grip kills it.
	await wait_seconds(0.5)
	var deer := fauna.spawn(ContentRegistry.get_def("fauna", &"deer"), 1.0, d.mouth())
	await _press_bite(d)
	check(player.last_bite == "bit deer, holding it", "The deer is held (%s)" % player.last_bite)
	check(deer.state == Creature.State.HELD and deer.held_by == d.net_id, "The deer is in the dragon's jaws")
	await wait_seconds(2.5)
	check(fauna.sim.get_creature(deer.id) == null, "Held in the jaws, the deer dies")
	var carcass := w_items().carried_by(d.net_id)
	check(carcass != null and carcass.fauna == &"deer", "...and the dragon carries its corpse")
	note("load", d.motion.load)
	check(d.motion.load > 0.5, "A deer is a heavy load (%.2f)" % d.motion.load)

	# Fly with it: it climbs, but slower than without.
	var y0 := d.global_position.y
	d.input.flap = true
	await wait_seconds(2.0)
	var climb_loaded := d.global_position.y - y0
	main().dragon_camera.yaw = d.motion.yaw + 0.8
	await wait_frames(5)
	await screenshot("carry_deer")
	if carcass != null:
		check(carcass.position.distance_to(d.carry_point()) < 0.5, "The corpse hangs from the mouth")
	d.input.bite = false
	d.input.flap = false
	await wait_physics_frames(3)
	check(carcass != null and carcass.carried_by == 0, "Released in the air, it drops")
	await _back_to(start)
	y0 = d.global_position.y
	d.input.flap = true
	await wait_seconds(2.0)
	d.input.flap = false
	var climb_free := d.global_position.y - y0
	await _back_to(start)
	note("climb", [climb_loaded, climb_free])
	check(climb_loaded < climb_free * 0.8, "Carrying a deer climbs slower (%.1f vs %.1f m)" % [climb_loaded, climb_free])

	# Clinging: in the air beside a tree trunk, bite with nothing to bite.
	var tree := _find_tree(d)
	check(not tree.is_empty(), "There should be a tree nearby")
	if tree.is_empty():
		return
	var base: Vector3 = tree["position"]
	var yaw := 0.0
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var chest_ahead := (d.chest() - d.global_position)
	chest_ahead.y = 0.0
	var at := base - forward * (chest_ahead.length() + 1.5) + Vector3.UP * 2.5
	session.teleport_local(at)
	d.motion.mode = DragonMode.AIR
	d.motion.yaw = yaw
	d.rotation.y = yaw
	d.input.look_yaw = yaw
	await wait_physics_frames(2)
	await _press_bite(d)
	check(d.motion.mode == DragonMode.CLING, "The dragon clings to the trunk (%s)" % DragonMode.NAMES[d.motion.mode])
	var held_at := d.global_position
	await wait_seconds(1.5)
	check(absf(d.global_position.y - held_at.y) < 0.2, "It hangs on without falling (pulled in to the bark: %.1f m)" % d.global_position.distance_to(held_at))
	main().dragon_camera.yaw = yaw + 1.2
	await wait_frames(10)
	await screenshot("cling")
	d.input.bite = false
	await wait_physics_frames(3)
	check(d.motion.mode == DragonMode.CLING, "It holds on with the bite let go (a climb)")
	d.input.descend = true
	await wait_physics_frames(3)
	d.input.descend = false
	check(d.motion.mode != DragonMode.CLING, "Descend drops it from the tree")
	check(await wait_for_landing(30.0), "...and it lands")
	fauna.paused = false


func _back_to(p: Vector3) -> void:
	main().session.teleport_local(p + Vector3.UP)
	main().dragon.motion.mode = DragonMode.AIR
	check(await wait_for_landing(30.0), "The dragon lands again")


func w_items() -> FoodItems:
	return world().items


## Presses Mouse 1 and keeps it held for a few ticks.
func _press_bite(d: Dragon) -> void:
	d.input.bite = false
	await wait_physics_frames(1)
	d.input.bite = true
	await wait_physics_frames(4)


func _find_tree(d: Dragon) -> Dictionary:
	var trees := main().session.combat.trees
	var p := d.global_position
	for ring in 30:
		for q in TerrainShape._ring_points(ring):
			var at := Vector2(p.x, p.z) + Vector2(q) * 20.0
			var h := world().shape.height_at(at.x, at.y)
			if h < 1.0:
				continue
			var t := trees.nearest_trunk(Vector3(at.x, h + 1.0, at.y), 12.0)
			if not t.is_empty():
				return t
	return {}
