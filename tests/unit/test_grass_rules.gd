extends GutTest
## GrassRules: thinning with distance, detail levels, the push of dragons
## and the bend it gives blades.


func _push(above: float, speed: float, flap: float = 0.0) -> Dictionary:
	return GrassRules.push(Vector3(0, 10.0 + above, 0), Vector3(speed, 0, 0), 10.0, 4.0, 12.0, flap)


func test_every_blade_near_then_constant_on_screen() -> void:
	assert_eq(GrassRules.keep(0.0), 1.0)
	assert_eq(GrassRules.keep(GrassRules.NEAR), 1.0)
	assert_almost_eq(GrassRules.keep(GrassRules.NEAR * 2.0), 0.25, 0.0001, "a quarter at twice NEAR")
	assert_almost_eq(GrassRules.keep(GrassRules.NEAR * 10.0), 0.01, 0.0001)
	# Blades per m² over the screen area a m² covers (∝ 1/d²) stays the same.
	var a := GrassRules.keep(40.0) * 40.0 * 40.0
	var b := GrassRules.keep(160.0) * 160.0 * 160.0
	assert_almost_eq(a / b, 1.0, 0.0001, "kept blades fall as fast as the ground shrinks on screen")


func test_far_blades_widen_up_to_a_limit() -> void:
	assert_eq(GrassRules.widen(10.0), 1.0)
	assert_almost_eq(GrassRules.widen(GrassRules.NEAR * 2.0), 2.0, 0.001)
	assert_eq(GrassRules.widen(10000.0), GrassRules.MAX_WIDEN)


func test_levels_hold_every_kept_blade() -> void:
	assert_eq(GrassRules.level_blades(0), GrassRules.TILE_BLADES)
	assert_eq(GrassRules.level_blades(1), GrassRules.TILE_BLADES / 4)
	assert_eq(GrassRules.level_for(0.0), 0, "the camera's own tile is full")
	var last := 0
	for d in range(0, 500, 5):
		var level := GrassRules.level_for(float(d))
		assert_true(level >= last, "levels only coarsen outward (%d m)" % d)
		last = level
		# Every blade a point of the tile keeps is in the mesh.
		assert_true(GrassRules.level_blades(level) >= GrassRules.keep(float(d)) * GrassRules.TILE_BLADES,
				"level %d holds the blades kept at %d m" % [level, d])
	assert_eq(GrassRules.level_for(5000.0), GrassRules.LEVELS - 1)


func test_far_fade() -> void:
	assert_eq(GrassRules.far_fade(100.0, 300.0), 1.0)
	assert_eq(GrassRules.far_fade(300.0, 300.0), 0.0)
	assert_between(GrassRules.far_fade(280.0, 300.0), 0.1, 0.9)


func test_slow_dragon_high_up_pushes_nothing() -> void:
	assert_eq(_push(30.0, 1.0), {}, "high and slow")
	assert_eq(_push(30.0, 40.0), {}, "fast but far above the grass")


func test_fast_low_pass_bends_fully() -> void:
	var p := _push(1.0, 20.0)
	assert_almost_eq(float(p["strength"]), 1.0, 0.001)
	assert_eq(p["dir"], Vector2(1, 0))
	assert_almost_eq(float(p["radius"]), 5.2, 0.001, "1.3 body lengths")
	var slow := _push(1.0, 6.0)
	assert_between(float(slow["strength"]), 0.05, 0.6, "a slower pass bends less")


func test_standing_dragon_flattens_a_little() -> void:
	var p := _push(0.0, 0.0)
	assert_almost_eq(float(p["strength"]), GrassRules.CONTACT, 0.001)
	assert_eq(p["dir"], Vector2.ZERO)


func test_downdraft_fades_with_height() -> void:
	var low := _push(2.0, 0.0, 1.0)
	var mid := _push(24.0, 0.0, 1.0)
	assert_gt(float(low["flap"]), 0.9)
	assert_between(float(mid["flap"]), 0.4, 0.6, "half way up the reach")
	assert_gt(float(mid["flap_radius"]), float(low["flap_radius"]), "spreads wider from higher up")
	assert_eq(_push(60.0, 0.0, 1.0), {}, "beyond 4 wingspans up")
	assert_eq(_push(10.0, 0.0, 0.0), {}, "no beat, no downdraft")


func test_bend_points_away_and_falls_off() -> void:
	var p := _push(0.5, 20.0)
	var beside := GrassRules.bend(p, Vector2(0, 1))
	assert_gt(beside.y, 0.0, "pushed away from the dragon")
	assert_gt(beside.x, 0.0, "and a little along its path")
	var farther := GrassRules.bend(p, Vector2(0, 4))
	assert_lt(farther.length(), beside.length(), "weaker farther out")
	assert_eq(GrassRules.bend(p, Vector2(0, 6)), Vector2.ZERO, "nothing outside the radius")


func test_downdraft_pushes_outward_all_round() -> void:
	var p := _push(3.0, 0.0, 1.0)
	p["strength"] = 0.0
	for a in 8:
		var dir := Vector2.from_angle(a * TAU / 8.0)
		var b := GrassRules.bend(p, dir * 3.0)
		assert_gt(b.dot(dir), 0.0, "outward at %d" % a)


func test_total_bend_is_capped() -> void:
	var p := _push(0.0, 30.0, 1.0)
	var b := GrassRules.total_bend(Vector2(0.6, 0), [p, p, p], Vector2(0.5, 0.5))
	assert_almost_eq(b.length(), GrassRules.MAX_BEND, 0.001)
	assert_eq(GrassRules.total_bend(Vector2(0.2, 0), [], Vector2.ZERO), Vector2(0.2, 0), "wind alone")


func test_texel_density() -> void:
	assert_eq(GrassRules.texel_density(0.0, 0.0, 10.0), 0.0, "no grass in the biome")
	assert_eq(GrassRules.texel_density(1.0, 0.1, 10.0), 1.0, "flat dry forest")
	assert_eq(GrassRules.texel_density(1.0, 1.2, 10.0), 0.0, "cliff")
	assert_eq(GrassRules.texel_density(1.0, 0.0, 0.1), 0.0, "at the water's edge")
	assert_almost_eq(GrassRules.texel_density(0.5, 0.0, 10.0), 0.5, 0.0001)


func _covered(noise: ZN_FastNoiseLite, cover: float) -> float:
	var inside := 0
	var n := 0
	for i in 60:
		for j in 60:
			n += 1
			if GrassRules.patch(noise.get_noise_2d(i * 0.37, j * 0.37), cover) > 0.5:
				inside += 1
	return float(inside) / n


func test_patches_cover_about_their_share() -> void:
	var noise := GrassRules.patch_noise(1)
	for cover in [0.3, 0.5, 0.7]:
		assert_almost_eq(_covered(noise, cover), cover, 0.12, "patches cover about %.0f %%" % (cover * 100.0))
	assert_eq(GrassRules.patch(0.9, 0.0), 0.0, "no cover, no patches")
	assert_eq(GrassRules.patch(-0.9, 1.0), 1.0, "full cover is an even cover")


func test_patch_noise_is_the_same_for_a_seed() -> void:
	var a := GrassRules.patch_noise(4)
	var b := GrassRules.patch_noise(4)
	var c := GrassRules.patch_noise(5)
	assert_eq(a.get_noise_2d(3.3, 7.1), b.get_noise_2d(3.3, 7.1))
	assert_ne(a.get_noise_2d(3.3, 7.1), c.get_noise_2d(3.3, 7.1))


func test_patched_density_and_height() -> void:
	assert_eq(GrassRules.patched(1.0, 1.2, 1.0, 0.1, 0.3), Vector2(1.0, 1.2), "full inside a patch")
	var between := GrassRules.patched(1.0, 1.2, 0.0, 0.1, 0.3)
	assert_almost_eq(between.x, 0.1, 0.0001, "sparse between patches")
	assert_almost_eq(between.y, 0.36, 0.0001, "and short")
	assert_eq(GrassRules.patched(0.8, 1.0, 0.0, 0.0, 0.4).x, 0.0, "bare between")
