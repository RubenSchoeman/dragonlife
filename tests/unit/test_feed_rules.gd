extends GutTest

var def := DragonDef.new()


func test_mouth_is_in_front_and_low() -> void:
	var m := FeedRules.mouth(def, Vector3(10, 5, 10), 0.0)
	assert_lt(m.z, 10.0 - def.body_length, "in front (-Z) of the body")
	assert_almost_eq(m.x, 10.0, 0.001)
	assert_lt(m.y, 5.0 + def.leg_length, "lowered below the chest")
	var turned := FeedRules.mouth(def, Vector3.ZERO, PI * 0.5)
	assert_lt(turned.x, -def.body_length, "facing -X after a quarter turn left")


func test_drinking_needs_water_close_below() -> void:
	assert_true(FeedRules.can_drink(Vector3(0, 1.0, 0), 0.5), "standing at the shore")
	assert_true(FeedRules.can_drink(Vector3(0, -1.0, 0), 4.0), "swimming")
	assert_false(FeedRules.can_drink(Vector3(0, 1.0, 0), 0.0), "dry land under the mouth")
	assert_false(FeedRules.can_drink(Vector3(0, 6.0, 0), 3.0), "too high above the water (a cliff, or flying)")


func test_food_reach() -> void:
	assert_true(FeedRules.food_in_reach(Vector3.ZERO, Vector3(0, -0.4, 2.0)))
	assert_false(FeedRules.food_in_reach(Vector3.ZERO, Vector3(0, 0, 5.0)))
	assert_true(FeedRules.food_in_reach(Vector3.ZERO, Vector3(0, 0, 3.2), FeedRules.REACH_SLACK))


func test_food_defs_load() -> void:
	var ids := FoodDef.all_ids()
	assert_true("meat" in ids, "meat exists: %s" % [ids])
	var meat := FoodDef.load_by_id(&"meat")
	assert_not_null(meat)
	assert_gt(meat.food, 0.0)
	assert_null(FoodDef.load_by_id(&"rocks"))


func test_food_item_dict_round_trip() -> void:
	var item := FoodItem.new(3, FoodDef.load_by_id(&"meat"), Vector3(1, 2, 3), 0.5)
	var copy := FoodItem.from_dict(item.to_dict())
	assert_not_null(copy)
	assert_eq(copy.def.id, &"meat")
	assert_eq(copy.position, Vector3(1, 2, 3))
	assert_almost_eq(copy.left, 0.5, 0.001)
	assert_null(FoodItem.from_dict({"kind": "food", "food": "rocks", "position": [0, 0, 0]}))
	assert_null(FoodItem.from_dict({"kind": "tree"}))
