extends Scenario
## Phase 6 play-test in one go: hunt, carry home, eat. A deer is gripped
## until it dies, its corpse flown 40 m "home" and dropped there, and eaten
## with held F (food fills, the corpse shrinks and goes). Then rotting: a
## corpse lying about and one being carried both rot away at `rot_at`. With a
## screen, every animal's corpse is drawn on its side and screenshotted.


## Height over the ground to rise before flying off with the corpse (m):
## above the forest's trees.
const TREETOP_CLEAR := 16.0


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var items := world().items
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	fauna.paused = true
	var hunt_at := d.global_position

	# Hunt: grip a deer until it dies.
	var deer := fauna.spawn(ContentRegistry.get_def("fauna", &"deer"), 1.0, d.mouth())
	d.input.bite = true
	await wait_seconds(3.0)
	check(fauna.sim.get_creature(deer.id) == null, "Held in the jaws, the deer dies")
	var corpse := items.carried_by(d.net_id)
	check(corpse != null and corpse.fauna == &"deer", "The dragon carries the deer's corpse (%s)" % player.last_bite)
	if corpse == null:
		return
	check(corpse.rot_at > world().clock.seconds + 60.0, "A fresh corpse rots later (in %.0f s)" % (corpse.rot_at - world().clock.seconds))
	check(absf(corpse.total_food() - ContentRegistry.get_def("fauna", &"deer").meat_for(1.0)) < 0.5, "It holds the deer's meat (%.0f food)" % corpse.total_food())

	# Carry it home: fly 40 m with it (toward dry land), brake, land, let go.
	# Up over the treetops first: flying into a trunk with W held grabs it
	# and perches on top (climbing.md).
	var yaw := _landward(hunt_at)
	d.motion.yaw = yaw
	d.rotation.y = yaw
	d.input.look_yaw = yaw
	d.input.flap = true
	var ground_y := world().shape.height_at(hunt_at.x, hunt_at.z)
	var deadline := Time.get_ticks_msec() + 10000
	while d.global_position.y < ground_y + TREETOP_CLEAR and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	d.input.move = Vector2(0.0, 1.0)
	deadline = Time.get_ticks_msec() + 15000
	while Vector2(d.global_position.x - hunt_at.x, d.global_position.z - hunt_at.z).length() < 40.0 and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	d.input.flap = false
	d.input.move = Vector2(0.0, -1.0)  # S in the air brakes
	check(await wait_for_landing(30.0), "The dragon lands at home with the corpse")
	d.input.move = Vector2.ZERO
	check(corpse.carried_by == d.net_id, "...still carrying it")
	var home := d.global_position
	note("carried", Vector2(home.x - hunt_at.x, home.z - hunt_at.z).length())
	check(Vector2(home.x - hunt_at.x, home.z - hunt_at.z).length() >= 35.0, "It was carried far")
	d.input.bite = false
	await wait_physics_frames(3)
	check(await wait_for_falls(), "It falls to the ground")
	check(corpse.carried_by == 0 and corpse.position.distance_to(home) < 6.0, "Dropped at home")
	var ground := world().shape.height_at(corpse.position.x, corpse.position.z)
	check(absf(corpse.position.y - ground) < 1.0, "It lies on the ground")
	main().dragon_camera.yaw = d.motion.yaw + 0.9
	await wait_frames(20)
	await screenshot("dropped_deer")

	# Eat it: food fills, the corpse shrinks and goes.
	var meat := corpse.total_food()
	DebugConsole.execute("setvital food 10")
	var food0 := d.vitals.food.value
	var size0 := FoodItems.draw_scale(corpse)
	d.input.eat = true
	# A deer is a small meal now (owner request 2026-11-24): look before it is gone.
	await wait_seconds(0.3)
	check(player.last_feed.begins_with("food"), "Holding F eats the corpse (%s)" % player.last_feed)
	check(corpse.left < 1.0 and FoodItems.draw_scale(corpse) < size0, "It shrinks as it is eaten (left %.2f)" % corpse.left)
	await screenshot("eating_deer")
	deadline = Time.get_ticks_msec() + 15000
	while items.items.has(corpse.id) and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	d.input.eat = false
	note("food", [food0, d.vitals.food.value, meat])
	check(not items.items.has(corpse.id), "Eaten up, the corpse is gone")
	check(d.vitals.food.value - food0 > meat * 0.8, "The deer filled the food bar by its meat (%.0f -> %.0f)" % [food0, d.vitals.food.value])

	# Rotting, on the ground.
	var msg := DebugConsole.execute("corpse rabbit 1 2")
	note("corpse_command", msg)
	var rotting := session.fauna.last_corpse
	check(rotting != null and rotting.fauna == &"rabbit" and items.items.has(rotting.id), "`corpse rabbit` puts a dead rabbit down (%s)" % msg)
	await wait_seconds(1.0)
	check(items.items.has(rotting.id), "It lies there before its time")
	await wait_seconds(2.5)
	check(not items.items.has(rotting.id), "It rots away at its time")

	# Rotting in the mouth: the carrier ends up with nothing.
	DebugConsole.execute("corpse rabbit 1 2")
	var carried := session.fauna.last_corpse
	carried.position = d.mouth()
	d.input.bite = true
	await wait_physics_frames(4)
	check(carried.carried_by == d.net_id, "Mouth 1 picks the rabbit up (%s)" % player.last_bite)
	await wait_seconds(3.0)
	check(not items.items.has(carried.id) and player.carried_item == 0, "Rotted in the mouth, it is gone and nothing is carried")
	d.input.bite = false

	# Every animal's corpse, lying on its side (screen runs).
	if World.has_visuals():
		var faunas := ContentRegistry.ids("fauna")
		# In a row along x, 40 m away from the dragon, seen from the free camera.
		var lineup := d.global_position + Vector3(0.0, 0.0, 40.0)
		var made: Array[FoodItem] = []
		for i in faunas.size():
			var p := lineup + Vector3((float(i) - (faunas.size() - 1) * 0.5) * 2.6, 0.0, 0.0)
			p.y = world().shape.height_at(p.x, p.z)
			made.append(fauna.make_corpse(ContentRegistry.get_def("fauna", faunas[i]), 1.0, p))
		lineup.y = world().shape.height_at(lineup.x, lineup.z)
		await wait_frames(2)
		var node: Node3D = items.get_node_or_null("Food%d" % made[0].id)
		check(node != null and node.get_node_or_null("Body") != null, "A corpse is drawn as its animal, not a lump")
		var cam := camera()
		cam.global_position = lineup + Vector3(0.0, 4.0, 9.0)
		cam.look_at(lineup + Vector3(0.0, 0.3, 0.0))
		cam.sync_look()
		await wait_seconds(1.0)
		await screenshot("corpses")
		for item in made:
			session.remove_food(item.id)
	fauna.paused = false


## The heading (yaw) from `from` whose ground 30-60 m away is highest above
## the sea, so the flight home ends on land.
func _landward(from: Vector3) -> float:
	var best := 0.0
	var best_h := -INF
	for i in 12:
		var yaw := float(i) * TAU / 12.0
		var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var low := INF
		for dist in [30.0, 45.0, 60.0]:
			var p: Vector3 = from + forward * dist
			low = minf(low, world().shape.height_at(p.x, p.z))
		if low > best_h:
			best_h = low
			best = yaw
	return best
