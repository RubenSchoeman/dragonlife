extends GutTest
## FireLightRules: fires close together share a light, only the nearest
## clusters get one, no light in daylight.


func _tree(at: Vector3, h := 6.0) -> FireSpot:
	var s := FireSpot.new()
	s.kind = FireSpot.PLANT
	s.position = at
	s.height = h
	return s


func _ground(at: Vector3) -> FireSpot:
	var s := FireSpot.new()
	s.position = at
	return s


func test_close_fires_share_one_light() -> void:
	var fires := [_tree(Vector3(0, 0, 0)), _tree(Vector3(4, 0, 0)), _ground(Vector3(2, 0, 3))]
	var picks := FireLightRules.pick(fires, Vector3.ZERO)
	assert_eq(picks.size(), 1)
	assert_almost_eq(picks[0].w, 2.5, 0.01, "two trees and burning ground")
	assert_between(picks[0].x, 0.0, 4.0, "the light sits among them")
	assert_gt(picks[0].y, 0.5, "up in the flames")


func test_far_apart_fires_get_their_own_light() -> void:
	var fires := [_tree(Vector3(0, 0, 0)), _tree(Vector3(30, 0, 0))]
	assert_eq(FireLightRules.pick(fires, Vector3.ZERO).size(), 2)


func test_only_the_nearest_clusters_are_lit() -> void:
	var fires: Array = []
	for i in 20:
		fires.append(_tree(Vector3(i * 20.0, 0, 0)))
	var picks := FireLightRules.pick(fires, Vector3(-5, 0, 0), 8)
	assert_eq(picks.size(), FireLightRules.MAX_LIGHTS)
	assert_lt(picks[7].x, 150.0, "the eight nearest")
	assert_eq(FireLightRules.pick(fires, Vector3(-500, 0, 0)).size(), 0, "too far: no lights")


func test_a_far_fire_still_feeds_a_lit_cluster() -> void:
	var fires: Array = []
	for i in 8:
		fires.append(_tree(Vector3(i * 20.0, 0, 0)))
	fires.append(_tree(Vector3(3, 0, 0)))
	var picks := FireLightRules.pick(fires, Vector3.ZERO, 8)
	assert_eq(picks.size(), 8)
	assert_almost_eq(picks[0].w, 2.0, 0.01)


func test_no_light_by_day_and_brighter_at_night() -> void:
	assert_eq(FireLightRules.energy(1.0, 0.0), 0.0)
	assert_gt(FireLightRules.energy(1.0, 1.0), FireLightRules.energy(1.0, 0.3))
	assert_gt(FireLightRules.energy(4.0, 1.0), FireLightRules.energy(1.0, 1.0), "a bigger fire is brighter")
	assert_gt(FireLightRules.light_range(4.0), FireLightRules.light_range(1.0), "and reaches further")
	assert_lte(FireLightRules.light_range(1000.0), FireLightRules.MAX_RANGE)
