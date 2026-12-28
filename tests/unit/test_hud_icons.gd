extends GutTest
## HudIcons: the cooldown pie (fix/climb-legs, owner play-test 2026-12-28:
## "Invalid polygon data, triangulation failed" at the end of a cooldown).


func test_sweep_skips_a_sliver_too_thin_to_fill() -> void:
	var c := Vector2(40.0, 40.0)
	assert_true(HudIcons.sweep_points(c, 24.0, 0.0).is_empty(), "Nothing left: nothing drawn")
	assert_true(HudIcons.sweep_points(c, 24.0, 0.002).is_empty(), "A 0.3 px sliver: skipped")
	assert_true(HudIcons.sweep_points(c, 24.0, -0.5).is_empty(), "Below zero: nothing drawn")


func test_sweep_pie_triangulates() -> void:
	var c := Vector2(40.0, 40.0)
	for f: float in [0.01, 0.1, 0.25, 0.5, 0.75, 0.99]:
		var pts := HudIcons.sweep_points(c, 24.0, f)
		assert_gt(pts.size(), 3, "A pie at %.2f" % f)
		assert_eq(pts[0], c, "Starts at the centre")
		assert_false(Geometry2D.triangulate_polygon(pts).is_empty(), "Fills at %.2f" % f)
		# It ends at the top (12 o'clock), shrinking clockwise toward it.
		assert_almost_eq(pts[-1], c + Vector2(0.0, -24.0), Vector2(0.001, 0.001), "Ends at the top")
