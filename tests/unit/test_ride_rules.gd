extends GutTest
## RideRules: which horses a human player may get on, speeds, the hit
## split, a thrown rider, the lance (docs/design/human_player.md, Part D).

var horse := FaunaDef.find(&"horse")


func _horse(at: Vector3 = Vector3.ZERO) -> Creature:
	var c := Creature.new(7, horse, 1.0, at)
	c.castle = &"fort_1"
	return c


func test_only_tame_rideable_free_horses_in_reach() -> void:
	assert_true(RideRules.can_mount(_horse(Vector3(2.0, 0.0, 0.0)), Vector3.ZERO), "a stable horse 2 m off")
	assert_false(RideRules.can_mount(_horse(Vector3(RideRules.MOUNT_REACH + 0.5, 0.0, 0.0)), Vector3.ZERO), "too far")
	assert_true(RideRules.can_mount(_horse(Vector3(1.0, 5.0, 0.0)), Vector3.ZERO), "reach is flat")
	var wild := _horse()
	wild.castle = &""
	assert_false(RideRules.can_mount(wild, Vector3.ZERO), "a wild horse cannot be ridden")
	wild.tame = true
	assert_true(RideRules.can_mount(wild, Vector3.ZERO), "one a player left can")
	var ridden := _horse()
	ridden.mount_id = 3
	assert_false(RideRules.can_mount(ridden, Vector3.ZERO), "ridden by a castle rider")
	var dead := _horse()
	dead.health = 0.0
	assert_false(RideRules.can_mount(dead, Vector3.ZERO))
	var held := _horse()
	held.held_by = 5
	assert_false(RideRules.can_mount(held, Vector3.ZERO), "in a dragon's mouth")
	var deer := Creature.new(8, FaunaDef.find(&"deer"), 1.0, Vector3.ZERO)
	deer.tame = true
	assert_false(RideRules.can_mount(deer, Vector3.ZERO), "a deer is not rideable")


func test_nearest() -> void:
	var far := _horse(Vector3(2.5, 0.0, 0.0))
	var near := _horse(Vector3(0.0, 0.0, 1.0))
	near.id = 9
	assert_eq(RideRules.nearest([far, near], Vector3.ZERO), near)
	assert_null(RideRules.nearest([], Vector3.ZERO))


func test_kinds_round_trip() -> void:
	var i := RideRules.kind_index(horse)
	assert_gt(i, 0, "the horse is rideable")
	assert_eq(RideRules.kind_of(i), horse)
	assert_eq(RideRules.kind_index(null), 0)
	assert_null(RideRules.kind_of(0))
	assert_eq(RideRules.kind_index(FaunaDef.find(&"deer")), 0)


func test_speeds_split_throw_and_lance() -> void:
	assert_almost_eq(RideRules.speed(horse, true), horse.run_speed, 0.001)
	assert_almost_eq(RideRules.speed(horse, false), horse.run_speed * RideRules.TROT, 0.001)
	var parts := RideRules.split(10.0)
	assert_almost_eq(parts[0], 7.0, 0.001, "the horse takes most")
	assert_almost_eq(parts[1], 3.0, 0.001)
	var human := HumanPlayerDef.default_def()
	assert_eq(RideRules.throw_damage(human, 0.0), 0.0, "thrown standing still: no harm")
	var gallop := RideRules.throw_damage(human, horse.run_speed)
	assert_between(gallop, human.max_health * 0.15, human.max_health * 0.4, "thrown at a gallop: about a quarter")
	var lance := WeaponDef.by_id(&"lance")
	assert_eq(RideRules.lance_damage(lance, lance.charge_min_speed - 0.5, horse.run_speed), 0.0, "too slow")
	assert_almost_eq(RideRules.lance_damage(lance, horse.run_speed, horse.run_speed), lance.damage, 0.001, "full at a gallop")
	assert_almost_eq(RideRules.lance_damage(lance, 10.0, 15.0), lance.damage * 10.0 / 15.0, 0.001)
	assert_gt(RideRules.wade_depth(horse), 0.5)
	assert_gt(RideRules.saddle_height(horse), 1.5)
