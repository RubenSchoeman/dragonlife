extends Scenario
## A bite takes what lies nearest the aim dot (the screen centre) of all
## that is in reach of the teeth: with a rabbit on one side of the mouth and
## a lizard on the other, aiming picks which is bitten; with food beside a
## rabbit, aiming at the food picks it up instead of biting the rabbit.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	fauna.paused = true

	# A rabbit to the right of the mouth, a lizard to the left: aim left.
	var spots := _beside_mouth(d)
	var rabbit := fauna.spawn(ContentRegistry.get_def("fauna", &"rabbit"), 1.0, spots[0])
	var lizard := fauna.spawn(ContentRegistry.get_def("fauna", &"lizard"), 1.0, spots[1])
	aim_dot_at(CombatRules.centre(lizard))
	await _press_bite(d)
	note("bite_left", player.last_bite)
	check(player.last_bite.contains("lizard"), "Aimed at the lizard, it is bitten (%s)" % player.last_bite)
	check(fauna.sim.get_creature(rabbit.id) != null and fauna.sim.get_creature(rabbit.id).health_fraction() >= 1.0, "The rabbit is untouched")
	await _let_go(d)

	# Aim right: the rabbit.
	aim_dot_at(CombatRules.centre(rabbit))
	await _press_bite(d)
	note("bite_right", player.last_bite)
	check(player.last_bite.contains("rabbit"), "Aimed at the rabbit, it is bitten (%s)" % player.last_bite)
	await _let_go(d)

	# Food on the left, a rabbit on the right: aim at the food.
	spots = _beside_mouth(d)
	var rabbit2 := fauna.spawn(ContentRegistry.get_def("fauna", &"rabbit"), 1.0, spots[0])
	var meat := session.spawn_food(ContentRegistry.get_def("foods", &"meat"), spots[1])
	aim_dot_at(meat.position)
	await _press_bite(d)
	note("bite_food", player.last_bite)
	check(player.last_bite.begins_with("picked up"), "Aimed at the food, it is picked up (%s)" % player.last_bite)
	check(meat.carried_by == d.net_id, "The food is in the mouth")
	check(fauna.sim.get_creature(rabbit2.id) != null and fauna.sim.get_creature(rabbit2.id).health_fraction() >= 1.0, "The rabbit beside it is untouched")
	await _let_go(d)


## Two points in bite reach, right and left of the mouth.
func _beside_mouth(d: Dragon) -> Array[Vector3]:
	var right := Vector3(cos(d.motion.yaw), 0.0, -sin(d.motion.yaw))
	var m := d.mouth()
	var ground_r := m + right * 0.9
	var ground_l := m - right * 0.9
	ground_r.y = world().shape.height_at(ground_r.x, ground_r.z)
	ground_l.y = world().shape.height_at(ground_l.x, ground_l.z)
	return [ground_r, ground_l]


## Presses Mouse 1 and keeps it held for a few ticks.
func _press_bite(d: Dragon) -> void:
	d.input.bite = false
	await wait_physics_frames(1)
	d.input.bite = true
	await wait_physics_frames(4)


## Lets go and clears whatever was dropped.
func _let_go(d: Dragon) -> void:
	d.input.bite = false
	await wait_physics_frames(3)
	var session := main().session
	for item: FoodItem in world().items.items.values():
		if item.carried_by == 0 and item.position.distance_to(d.mouth()) < 4.0:
			session.remove_food(item.id)
	await wait_seconds(1.2)
