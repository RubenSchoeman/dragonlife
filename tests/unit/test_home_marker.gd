extends GutTest
## HomeMarker: how visible the way home is by distance, and where on screen
## it goes (on the home, or on the edge toward it). See docs/design/hunting.md.

const SIZE := Vector2(1280.0, 720.0)


func test_hidden_near_home_and_full_far_away() -> void:
	assert_eq(HomeMarker.alpha(0.0), 0.0)
	assert_eq(HomeMarker.alpha(HomeMarker.HIDE_NEAR), 0.0)
	assert_almost_eq(HomeMarker.alpha((HomeMarker.HIDE_NEAR + HomeMarker.FULL_FROM) * 0.5), HomeMarker.ALPHA * 0.5, 0.001)
	assert_eq(HomeMarker.alpha(HomeMarker.FULL_FROM), HomeMarker.ALPHA)
	assert_eq(HomeMarker.alpha(5000.0), HomeMarker.ALPHA)


func test_on_screen_it_sits_on_the_home() -> void:
	var spot := HomeMarker.place(Vector2(300.0, 200.0), false, SIZE)
	assert_eq(spot[0], Vector2(300.0, 200.0))
	assert_false(spot[1])


func test_off_screen_it_sits_on_the_edge_toward_the_home() -> void:
	var spot := HomeMarker.place(Vector2(3000.0, 360.0), false, SIZE)
	assert_true(spot[1])
	assert_almost_eq((spot[0] as Vector2).x, SIZE.x - HomeMarker.EDGE_INSET, 0.01)
	assert_almost_eq((spot[0] as Vector2).y, 360.0, 0.01)
	assert_almost_eq((spot[2] as Vector2).x, 1.0, 0.001)


func test_behind_it_points_the_other_way_and_low() -> void:
	# Behind the camera the projected point is mirrored: a home behind and to
	# the right projects to the left.
	var spot := HomeMarker.place(Vector2(100.0, 360.0), true, SIZE)
	assert_true(spot[1])
	var at: Vector2 = spot[0]
	assert_gt(at.x, SIZE.x * 0.5, "Behind and right shows on the right")
	assert_gt(at.y, SIZE.y * 0.5, "Behind shows below the middle")
	var inner := Rect2(Vector2.ONE * (HomeMarker.EDGE_INSET - 0.01), SIZE - Vector2.ONE * (HomeMarker.EDGE_INSET * 2.0 - 0.02))
	assert_true(inner.has_point(at), "On the inset edge, not off the screen (%s)" % at)


func test_straight_behind_shows_at_the_bottom() -> void:
	var spot := HomeMarker.place(SIZE * 0.5, true, SIZE)
	assert_almost_eq((spot[0] as Vector2).y, SIZE.y - HomeMarker.EDGE_INSET, 0.01)


func test_distance_text() -> void:
	assert_eq(HomeMarker.distance_text(340.4), "340 m")
	assert_eq(HomeMarker.distance_text(1234.0), "1.2 km")
