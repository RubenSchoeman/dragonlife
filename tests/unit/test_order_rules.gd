extends GutTest
## OrderRules (where an ordered mate or young goes and belongs, how the
## order is saved) and HostileRules (what one told to attack goes for).


func test_orders_from_emotes() -> void:
	assert_eq(OrderRules.of_emote(EmoteRules.FOLLOW), OrderRules.FOLLOW)
	assert_eq(OrderRules.of_emote(EmoteRules.ALL_ATTACK), OrderRules.ATTACK)
	assert_eq(OrderRules.of_emote(EmoteRules.ALL_HOME), OrderRules.HOME)
	assert_eq(OrderRules.of_emote(EmoteRules.STAY), OrderRules.STAY)
	assert_eq(OrderRules.of_emote(EmoteRules.MATING_CALL), &"", "the mating call is no order")
	assert_eq(OrderRules.of_emote(&"dance"), &"")
	assert_true(OrderRules.follows(OrderRules.FOLLOW))
	assert_true(OrderRules.follows(OrderRules.ATTACK))
	assert_false(OrderRules.follows(OrderRules.STAY))
	assert_false(OrderRules.follows(OrderRules.HOME))


func test_only_walking_dragons_obey() -> void:
	assert_true(OrderRules.obeys(false, false))
	assert_false(OrderRules.obeys(true, false), "an egg")
	assert_false(OrderRules.obeys(false, true), "a grown young leaving")


func test_records() -> void:
	var rec := {}
	assert_eq(OrderRules.read(rec), OrderRules.HOME, "no order: home")
	OrderRules.write(rec, OrderRules.STAY, Vector3(1.234, 2.0, -3.5))
	assert_eq(OrderRules.read(rec), OrderRules.STAY)
	assert_almost_eq(OrderRules.read_stay(rec), Vector3(1.23, 2.0, -3.5), Vector3.ONE * 0.011)
	assert_true(JSON.parse_string(JSON.stringify(rec)) != null, "plain JSON")
	OrderRules.write(rec, OrderRules.FOLLOW)
	assert_eq(OrderRules.read(rec), OrderRules.FOLLOW)
	assert_eq(OrderRules.read_stay(rec), Vector3.INF, "the stay spot goes")
	assert_eq(OrderRules.read({"order": "dance"}), OrderRules.HOME, "an unknown order is home")


func test_anchor() -> void:
	var nest := Vector3(0, 10, 0)
	var stay := Vector3(50, 10, 0)
	var owner := Vector3(300, 20, 0)
	assert_eq(OrderRules.anchor(OrderRules.HOME, nest, stay, owner, true), nest)
	assert_eq(OrderRules.anchor(OrderRules.STAY, nest, stay, owner, true), stay)
	assert_eq(OrderRules.anchor(OrderRules.STAY, nest, Vector3.INF, owner, true), nest, "no spot: the nest")
	assert_eq(OrderRules.anchor(OrderRules.FOLLOW, nest, Vector3.INF, owner, true), owner)
	assert_eq(OrderRules.anchor(OrderRules.ATTACK, nest, Vector3.INF, owner, true), owner)
	assert_eq(OrderRules.anchor(OrderRules.FOLLOW, nest, Vector3.INF, owner, false), nest, "owner away: the nest")


func test_escort_keeps_its_distance() -> void:
	var near := OrderRules.escort(Vector3(0, 0, 5), true, true, Vector3.ZERO, false, OrderRules.MATE_KEEP)
	assert_eq(near["target"], Vector3.INF, "close enough: it stands")
	assert_false(near["fly"])
	var far := OrderRules.escort(Vector3(0, 0, 12), true, true, Vector3.ZERO, false, OrderRules.MATE_KEEP)
	assert_almost_eq(far["target"], Vector3(0, 0, OrderRules.MATE_KEEP * 0.5), Vector3.ONE * 0.01, "it walks to near its owner")
	assert_false(far["fly"])
	assert_false(far["run"], "walking within the run gap")
	var farther := OrderRules.escort(Vector3(0, 0, 40), true, true, Vector3.ZERO, false, OrderRules.MATE_KEEP)
	assert_true(farther["run"], "runs to catch up")
	var landing := OrderRules.escort(Vector3(0, 20, 3), false, true, Vector3.ZERO, false, OrderRules.MATE_KEEP)
	assert_ne(landing["target"], Vector3.INF, "in the air with its owner down: it lands by it")
	assert_false(landing["fly"])


func test_escort_flies_after_a_flying_owner() -> void:
	var up := OrderRules.escort(Vector3(0, 0, 5), true, true, Vector3(0, 30, 0), true, OrderRules.MATE_KEEP)
	assert_true(up["fly"])
	assert_eq(up["target"], Vector3(0, 30, 0), "it flies after it")
	var walker := OrderRules.escort(Vector3(0, 0, 20), true, false, Vector3(0, 30, 0), true, 5.0)
	assert_false(walker["fly"], "a hatchling walks below")
	assert_almost_eq(walker["target"], Vector3(0, 30, 2.5), Vector3.ONE * 0.01)


func test_catch_up() -> void:
	assert_false(OrderRules.must_catch_up(Vector3.ZERO, Vector3(200, 50, 0)))
	assert_true(OrderRules.must_catch_up(Vector3.ZERO, Vector3(300, 0, 0)))
	# Yaw 0 faces -z: behind is +z.
	var spot := OrderRules.catch_up_spot(Vector3.ZERO, 0.0, 0)
	assert_almost_eq(spot, Vector3(0, 0, OrderRules.CATCH_UP_BEHIND), Vector3.ONE * 0.01)
	assert_ne(OrderRules.catch_up_spot(Vector3.ZERO, 0.0, 1), OrderRules.catch_up_spot(Vector3.ZERO, 0.0, 2), "spread sideways")


func test_hostile_flags() -> void:
	assert_false(HostileRules.is_hostile(HostileRules.candidate(1, Vector3.ZERO)), "a deer passing by")
	assert_true(HostileRules.is_hostile(HostileRules.candidate(1, Vector3.ZERO, false, true)))
	assert_true(HostileRules.is_hostile(HostileRules.candidate(1, Vector3.ZERO, false, false, true)))
	assert_true(HostileRules.is_hostile(HostileRules.candidate(1, Vector3.ZERO, false, false, false, true)))
	assert_true(HostileRules.is_hostile(HostileRules.candidate(1, Vector3.ZERO, false, false, false, false, true)))
	assert_eq(HostileRules.body_key(7), -7)
	assert_true(HostileRules.is_body(HostileRules.body_key(7)))
	assert_false(HostileRules.is_body(HostileRules.creature_key(7)))


func test_pick_nearest_hostile_within_range() -> void:
	var c: Array[Dictionary] = [
		HostileRules.candidate(1, Vector3(10, 0, 0)),  # not hostile
		HostileRules.candidate(2, Vector3(40, 0, 0), false, false, true),
		HostileRules.candidate(3, Vector3(30, 0, 0), false, true),
		HostileRules.candidate(4, Vector3(HostileRules.RANGE + 5.0, 0, 0), false, true),
	]
	assert_eq(HostileRules.pick(c, Vector3.ZERO), 3, "the nearest hostile")
	var only_far: Array[Dictionary] = [c[0], c[3]]
	assert_eq(HostileRules.pick(only_far, Vector3.ZERO), 0, "none in range")


func test_owners_target_comes_first() -> void:
	var c: Array[Dictionary] = [
		HostileRules.candidate(-5, Vector3(10, 0, 0), false, true),
		HostileRules.candidate(8, Vector3(70, 0, 0), true),  # struck by the owner, out of RANGE but in LEASH
	]
	assert_eq(HostileRules.pick(c, Vector3.ZERO), 8, "what the owner fights first")


func test_keeps_the_current_one_on_a_leash() -> void:
	var c: Array[Dictionary] = [
		HostileRules.candidate(2, Vector3(10, 0, 0), false, true),
		HostileRules.candidate(3, Vector3(80, 0, 0), false, true),
	]
	assert_eq(HostileRules.pick(c, Vector3.ZERO, 3), 3, "keeps the one it fights within the leash")
	c[1]["pos"] = Vector3(HostileRules.LEASH + 5.0, 0, 0)
	assert_eq(HostileRules.pick(c, Vector3.ZERO, 3), 2, "let go past the leash")
	assert_true(HostileRules.remembered(10.0, 10.0 + HostileRules.GRUDGE))
	assert_false(HostileRules.remembered(10.0, 10.1 + HostileRules.GRUDGE))
