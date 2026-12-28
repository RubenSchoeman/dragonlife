extends GutTest
## GustRules: the wing gust's cone, push and knock-down
## (docs/design/wing_gust.md).

var def: DragonDef


func before_each() -> void:
	def = DragonDef.new()


func test_axis_points_forward_and_down() -> void:
	var ground := GustRules.axis(0.0, false)
	assert_almost_eq(ground.length(), 1.0, 0.001)
	assert_lt(ground.z, -0.9, "forward is -Z")
	assert_lt(ground.y, 0.0, "a little down")
	var air := GustRules.axis(0.0, true)
	assert_lt(air.y, ground.y, "further down in the air")
	var turned := GustRules.axis(PI * 0.5, false)
	assert_lt(turned.x, -0.9, "facing -X")


func test_cone_in_front_not_behind_or_beside() -> void:
	var chest := Vector3(0, 2, 0)
	var dir := GustRules.axis(0.0, false)
	var r := 0.4
	assert_true(GustRules.hits(def, chest, dir, Vector3(0, 0.5, -6), r), "straight ahead on the ground")
	assert_true(GustRules.hits(def, chest, dir, Vector3(1.5, 0.5, -6), r), "a little to the side")
	assert_false(GustRules.hits(def, chest, dir, Vector3(6, 0.5, -1), r), "not well to the side")
	assert_false(GustRules.hits(def, chest, dir, Vector3(0, 0.5, 6), r), "not behind")
	assert_true(GustRules.hits(def, chest, dir, chest + Vector3(0.8, 0, 0.3), r), "anything right at the chest")


func test_reach() -> void:
	var chest := Vector3.ZERO
	var dir := Vector3(0, 0, -1)
	assert_true(GustRules.hits(def, chest, dir, Vector3(0, 0, -(def.gust_reach + 0.3)), 0.4), "its near side within the reach")
	assert_false(GustRules.hits(def, chest, dir, Vector3(0, 0, -(def.gust_reach + 1.0)), 0.4), "beyond it")
	assert_true(GustRules.hits(def, chest, dir, Vector3(0, 0, -(def.gust_reach + 1.0)), 0.4, 1.0), "with slack")


func test_a_big_body_off_the_axis_is_still_caught() -> void:
	var dir := Vector3(0, 0, -1)
	var at := Vector3(4.5, 0, -6)
	assert_false(GustRules.hits(def, Vector3.ZERO, dir, at, 0.2), "a small one there is missed")
	assert_true(GustRules.hits(def, Vector3.ZERO, dir, at, 2.5), "a big one reaching into the cone is caught")


func test_push_falls_off_with_distance_and_size() -> void:
	var near := GustRules.knock(def, 0.0, 1.5, 1.5)
	var far := GustRules.knock(def, def.gust_reach, 1.5, 1.5)
	assert_almost_eq(near, def.gust_knock, 0.001, "full at the chest on its own size")
	assert_almost_eq(far, def.gust_knock * GustRules.FAR, 0.001, "FAR at the reach")
	assert_almost_eq(GustRules.knock(def, 0.0, 1.5, 0.3), def.gust_knock * GustRules.KNOCK_MAX, 0.001, "small ones fly, up to KNOCK_MAX")
	assert_almost_eq(GustRules.knock(def, 0.0, 1.5, 15.0), def.gust_knock * GustRules.KNOCK_MIN, 0.001, "big ones barely move")


func test_only_small_ones_are_knocked_down() -> void:
	assert_true(GustRules.knocks_down(1.2, 0.18), "a man")
	assert_true(GustRules.knocks_down(1.2, 0.83), "a big deer")
	assert_true(GustRules.knocks_down(1.2, 0.8), "a cow")
	assert_false(GustRules.knocks_down(1.2, 0.96), "not a horse")
	assert_false(GustRules.knocks_down(0.2, 0.18), "a newly hatched dragon cannot floor a man")


func test_down_time_falls_off_but_has_a_floor() -> void:
	assert_almost_eq(GustRules.down_seconds(def, 0.0), def.gust_down, 0.001)
	assert_lt(GustRules.down_seconds(def, def.gust_reach), def.gust_down)
	def.gust_down = 0.2
	assert_almost_eq(GustRules.down_seconds(def, 0.0), GustRules.DOWN_MIN, 0.001, "at least DOWN_MIN")


func test_away_from_the_chest() -> void:
	var a := GustRules.away(Vector3.ZERO, 0.0, Vector3(3, 0, -4), false)
	assert_almost_eq(a.y, 0.0, 0.001, "flat")
	assert_almost_eq(a.x, 0.6, 0.001)
	var lifted := GustRules.away(Vector3.ZERO, 0.0, Vector3(0, 0, -4), true)
	assert_gt(lifted.y, 0.1, "knocked down: lifted a little")
	var under := GustRules.away(Vector3.ZERO, 0.0, Vector3(0, -1, 0), false)
	assert_lt(under.z, -0.99, "right under it: along the facing")


func test_reach_grows_with_the_stage() -> void:
	assert_true(GrowthRules.LENGTHS.has(&"gust_reach"))


func test_a_tall_body_close_by_is_caught_but_not_one_overhead() -> void:
	var dir := GustRules.axis(0.0, false)
	assert_true(GustRules.hits(def, Vector3.ZERO, dir, Vector3(0, 3.6, -5), 1.5), "a big dragon's middle over the chest's line")
	assert_false(GustRules.hits(def, Vector3.ZERO, dir, Vector3(0, 8, -2), 0.4), "not something high overhead")
	var air := GustRules.axis(0.0, true)
	assert_true(GustRules.hits(def, Vector3.ZERO, air, Vector3(0, -5, -5), 0.4), "a flier blows what is under and ahead of it")
