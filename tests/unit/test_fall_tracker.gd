extends GutTest


func test_landing_reports_the_fastest_recent_fall() -> void:
	var f := FallTracker.new()
	assert_eq(f.observe(DragonMode.AIR, -5.0), 0.0)
	assert_eq(f.observe(DragonMode.AIR, -20.0), 0.0)
	# The impact tick: move_and_slide has zeroed the speed already.
	assert_eq(f.observe(DragonMode.AIR, 0.0), 0.0, "still in air mode on the impact tick")
	assert_eq(f.observe(DragonMode.GROUND, 0.0), 20.0, "landing reports the fall speed")
	assert_eq(f.observe(DragonMode.GROUND, 0.0), 0.0, "only once")


func test_old_speeds_and_water_do_not_count() -> void:
	var f := FallTracker.new()
	f.observe(DragonMode.AIR, -30.0)
	for i in FallTracker.WINDOW:
		f.observe(DragonMode.AIR, -2.0)
	assert_eq(f.observe(DragonMode.GROUND, 0.0), 2.0, "a fast fall long ago is forgotten")
	f.observe(DragonMode.AIR, -25.0)
	assert_eq(f.observe(DragonMode.SWIM, 0.0), 0.0, "splashing into water does not hurt")


func test_ground_to_ground_and_clear() -> void:
	var f := FallTracker.new()
	assert_eq(f.observe(DragonMode.GROUND, -6.0), 0.0, "a short drop in ground mode is not a landing")
	f.observe(DragonMode.AIR, -30.0)
	f.clear()
	assert_eq(f.observe(DragonMode.GROUND, 0.0), 0.0, "a teleport forgets the fall")


func test_fall_damage_numbers() -> void:
	var def := DragonDef.new()
	assert_eq(Vitals.fall_damage(def, 10.0), 0.0, "slow landings are free")
	assert_almost_eq(Vitals.fall_damage(def, 18.0), 16.0, 0.001, "a full dive costs ~16")
