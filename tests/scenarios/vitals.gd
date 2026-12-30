extends Scenario
## Phase 5: food and water run down; empty food hurts; the dragon eats
## food put in front of it and drinks at the shore and while swimming.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	var v := d.vitals
	check(await wait_for_landing(60.0), "The dragon should land after spawning")

	# Drain: a few seconds of rest cost a little food and water.
	var food0 := v.food.value
	var water0 := v.water.value
	await wait_seconds(3.0)
	check(v.food.value < food0 and v.water.value < water0, "Food and water should go down over time")
	check(v.water.value < food0 - (food0 - v.food.value), "Water should go down faster than food")

	# Eating: hungry dragon, meat in front of it.
	DebugConsole.execute("setvital food 30")
	var out := DebugConsole.execute("food meat")
	note("food_command", out)
	check(world().items.items.size() == 1, "The food command should put one item down")
	var item: FoodItem = world().items.items.values()[0]
	note("meat_distance_to_mouth", item.position.distance_to(d.mouth()))
	check(item.position.distance_to(d.mouth()) < FeedRules.FOOD_REACH, "The meat should be within reach of the mouth")
	# Look from the side so the meat and the lowered head show.
	main().dragon_camera.yaw = d.motion.yaw + PI * 0.5
	await wait_frames(20)
	d.input.eat = true
	await wait_seconds(0.5)
	check(d.eating, "Holding eat should show the dragon eating")
	check(player.last_feed == "food:meat", "The dragon should be eating the meat (%s)" % player.last_feed)
	await wait_seconds(2.5)
	d.input.eat = false
	main().dragon_camera.yaw = d.motion.yaw
	note("food_after_meat", v.food.value)
	check(v.food.value > 30.0 + item.def.food * 0.9, "A whole meat chunk should give its food (%.1f)" % v.food.value)
	check(world().items.items.is_empty(), "Eaten meat should be gone")

	# Eating with nothing in reach does nothing.
	DebugConsole.execute("setvital food 50")
	d.input.eat = true
	await wait_seconds(1.0)
	d.input.eat = false
	check(player.last_feed == "nothing" and v.food.value < 50.0, "Eating with no food or water in reach gives nothing (%s)" % player.last_feed)

	# Starving hurts.
	DebugConsole.execute("setvital food 0")
	var health0 := v.health.value
	await wait_seconds(3.0)
	note("starve_loss_3s", health0 - v.health.value)
	check(health0 - v.health.value > 2.0, "An empty stomach should cost health (%.2f in 3 s)" % (health0 - v.health.value))
	DebugConsole.execute("setvital food 100")

	# Drinking at the shore: stand at the water's edge facing the water.
	var shape := world().shape
	# The test level's pool: from its dry shore toward its middle.
	var start := Vector2(d.global_position.x, d.global_position.z)
	var spot := shape.find_water(start, 3.0)
	check(spot != Vector2.INF, "There should be water near the spawn")
	var dir := (TestLevelShape.POOL_CENTRE - start).normalized()
	var land := TestLevelShape.POOL_CENTRE - dir * 50.0
	var stand := land
	for i in 200:
		var next := stand + dir * 0.5
		if shape.water_depth_at(next.x, next.y) > 0.2:
			break
		stand = next
	var yaw := atan2(-dir.x, -dir.y)
	session.teleport_local(Vector3(stand.x, shape.height_at(stand.x, stand.y) + 1.0, stand.y))
	d.motion.yaw = yaw
	d.rotation.y = yaw
	d.input.look_yaw = yaw
	main().dragon_camera.yaw = yaw
	check(await wait_for_landing(30.0), "The dragon should stand at the shore")
	var m := d.mouth()
	note("shore_mouth", [m, shape.water_depth_at(m.x, m.z)])
	DebugConsole.execute("setvital water 20")
	d.input.eat = true
	await wait_seconds(2.0)
	d.input.eat = false
	note("water_after_shore", v.water.value)
	check(player.last_feed == "water", "At the shore the dragon should drink (%s)" % player.last_feed)
	check(v.water.value > 20.0 + d.def.drink_rate, "Two seconds of drinking should fill a lot of water (%.1f)" % v.water.value)

	# Drinking while swimming.
	var deep := TestLevelShape.POOL_CENTRE
	session.teleport_local(Vector3(deep.x, TerrainShape.SEA_LEVEL - d.def.float_depth, deep.y))
	await wait_physics_frames(120)
	check(d.motion.mode == DragonMode.SWIM, "The dragon should swim in deep water")
	DebugConsole.execute("setvital water 10")
	d.input.eat = true
	await wait_seconds(1.0)
	d.input.eat = false
	check(player.last_feed == "water" and v.water.value > 30.0, "A swimming dragon can drink (%s, %.1f)" % [player.last_feed, v.water.value])
	check(DebugConsole.execute("vitals").contains("water"), "The vitals command should describe the vitals")

	# World ratios change the drain: no hunger, ten times the thirst.
	note("setting", DebugConsole.execute("setting hunger 0"))
	DebugConsole.execute("setting thirst 10")
	DebugConsole.execute("setvital food 50")
	DebugConsole.execute("setvital water 50")
	await wait_seconds(2.0)
	note("ratio_drain", [v.food.value, v.water.value])
	check(is_equal_approx(v.food.value, 50.0), "With hunger 0 food should not drain (%.2f)" % v.food.value)
	check(v.water.value < 50.0 - 10.0 * 2.0 * d.def.water_drain * 0.9, "With thirst 10 water should drain ten times as fast (%.2f)" % v.water.value)
	check(DebugConsole.execute("setting hunger -1").contains("ratio"), "A bad ratio should be refused")
	check(DebugConsole.execute("difficulty") .contains("custom"), "Changed ratios are a custom difficulty")
	DebugConsole.execute("difficulty normal")
	check(session.settings.preset_name() == "normal", "difficulty normal should restore the ratios")
