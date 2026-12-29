extends GutTest
## NightVisionRules (docs/design/night_vision.md).


func test_refused_for_eggs_and_the_dead() -> void:
	assert_eq(NightVisionRules.refusal(false, false), "")
	assert_ne(NightVisionRules.refusal(true, false), "")
	assert_ne(NightVisionRules.refusal(false, true), "")


func test_darkness_from_night_and_caves() -> void:
	assert_eq(NightVisionRules.darkness(1.0, 0.0), 0.0, "a bright day outside")
	assert_eq(NightVisionRules.darkness(0.0, 0.0), 1.0, "night")
	assert_eq(NightVisionRules.darkness(1.0, 1.0), 1.0, "deep in a cave by day")
	assert_almost_eq(NightVisionRules.darkness(0.7, 0.5), 0.5, 0.0001)


func test_eyes_adjust_over_the_fade() -> void:
	var level := 0.0
	level = NightVisionRules.glide(level, true, NightVisionRules.FADE * 0.5)
	assert_almost_eq(level, 0.5, 0.0001)
	level = NightVisionRules.glide(level, true, 10.0)
	assert_eq(level, 1.0)
	level = NightVisionRules.glide(level, false, 10.0)
	assert_eq(level, 0.0)


func test_strength_needs_the_dark() -> void:
	assert_eq(NightVisionRules.strength(1.0, 0.0), 0.0, "nothing on a bright day")
	assert_eq(NightVisionRules.strength(0.0, 1.0), 0.0, "nothing while off")
	assert_almost_eq(NightVisionRules.strength(1.0, 1.0), 1.0, 0.0001)
	assert_lt(NightVisionRules.strength(1.0, 0.2), NightVisionRules.strength(1.0, 0.6), "stronger the darker it is")


func test_picture_brightens_and_thins_the_fog() -> void:
	assert_eq(NightVisionRules.ambient_energy(0.3, 0.0, 1.0), 0.3, "off: as it was")
	assert_almost_eq(NightVisionRules.ambient_energy(0.3, 1.0, 1.0), NightVisionRules.AMBIENT, 0.0001)
	assert_gt(NightVisionRules.ambient_energy(0.3, 1.0, 2.0), NightVisionRules.ambient_energy(0.3, 1.0, 1.0), "upgraded sight is brighter")
	assert_eq(NightVisionRules.ambient_energy(2.0, 1.0, 1.0), 2.0, "never darker than without it")
	var cave_fog := 0.03
	assert_lt(NightVisionRules.fog_density(cave_fog, 1.0, 120.0), NightVisionRules.fog_density(cave_fog, 1.0, 60.0), "a longer reach thins the fog more")
	assert_eq(NightVisionRules.fog_density(0.0005, 1.0, 30.0), 0.0005, "never thicker than without it")
	assert_eq(NightVisionRules.saturation(0.0), 1.0)
	assert_almost_eq(NightVisionRules.saturation(1.0), NightVisionRules.SATURATION, 0.0001)
	assert_true(NightVisionRules.ambient_color(Color.RED, 1.0).is_equal_approx(NightVisionRules.TINT), "full: the tint")
	assert_lt(NightVisionRules.fog_density(cave_fog, 1.0, 60.0), cave_fog, "the base reach sees further than the cave fog lets you")
	assert_almost_eq(1.0 - exp(-NightVisionRules.fog_density(cave_fog, 1.0, 60.0) * 60.0), 0.5, 0.05, "about half faded at the reach")
	assert_almost_eq(NightVisionRules.TINT.s, 0.0, 0.0001, "neutral, no tint")
