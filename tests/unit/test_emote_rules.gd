extends GutTest
## EmoteRules: who gets which emotes, their reach, and the sector the mouse
## points at in the radial menu.


func test_relation() -> void:
	assert_eq(EmoteRules.relation(false, false), &"", "not a dragon: no emotes")
	assert_eq(EmoteRules.relation(false, true), &"")
	assert_eq(EmoteRules.relation(true, false), EmoteRules.UNKNOWN)
	assert_eq(EmoteRules.relation(true, true), EmoteRules.FAMILY)


func test_unknown_dragons_get_the_mating_call_only() -> void:
	assert_eq(EmoteRules.menu(EmoteRules.UNKNOWN), [EmoteRules.MATING_CALL])
	assert_true(EmoteRules.allowed(EmoteRules.UNKNOWN, EmoteRules.MATING_CALL))
	assert_false(EmoteRules.allowed(EmoteRules.UNKNOWN, EmoteRules.FOLLOW), "no orders to strangers")
	assert_eq(EmoteRules.menu(&""), [], "no menu for a deer")


func test_family_gets_the_orders_for_one_and_for_all() -> void:
	var m := EmoteRules.menu(EmoteRules.FAMILY)
	assert_eq(m.size(), 8)
	for e: StringName in [EmoteRules.FOLLOW, EmoteRules.STAY, EmoteRules.HOME, EmoteRules.ATTACK,
			EmoteRules.ALL_FOLLOW, EmoteRules.ALL_STAY, EmoteRules.ALL_HOME, EmoteRules.ALL_ATTACK]:
		assert_true(e in m, String(e))
		assert_true(EmoteRules.exists(e))
		assert_ne(EmoteRules.label(e), String(e), "has a label")
	assert_false(EmoteRules.allowed(EmoteRules.FAMILY, EmoteRules.MATING_CALL), "no mating call to family")


func test_orders() -> void:
	assert_eq(EmoteRules.order_of(EmoteRules.FOLLOW), &"follow")
	assert_eq(EmoteRules.order_of(EmoteRules.ALL_ATTACK), &"attack")
	assert_eq(EmoteRules.order_of(EmoteRules.MATING_CALL), &"")
	assert_true(EmoteRules.is_all(EmoteRules.ALL_STAY))
	assert_false(EmoteRules.is_all(EmoteRules.STAY))


func test_reach() -> void:
	assert_true(EmoteRules.in_range(EmoteRules.MATING_CALL, EmoteRules.CALL_RANGE - 1.0))
	assert_false(EmoteRules.in_range(EmoteRules.MATING_CALL, EmoteRules.CALL_RANGE + 1.0))
	assert_true(EmoteRules.in_range(EmoteRules.FOLLOW, 100.0), "orders reach farther")
	assert_false(EmoteRules.in_range(EmoteRules.FOLLOW, TargetRules.KEEP_RANGE + 1.0))
	assert_almost_eq(EmoteRules.CALL_REST, Dragon.DISPLAY_ANIM + Dragon.DISPLAY_REST, 0.001)


func test_sector_of_the_mouse() -> void:
	assert_eq(EmoteRules.sector(Vector2.ZERO, 8), -1, "the centre chooses nothing")
	assert_eq(EmoteRules.sector(Vector2(5, -5), 8), -1, "inside the dead zone")
	assert_eq(EmoteRules.sector(Vector2(0, -80), 8), 0, "up is the first")
	assert_eq(EmoteRules.sector(Vector2(80, 0), 8), 2, "right, a quarter clockwise")
	assert_eq(EmoteRules.sector(Vector2(0, 80), 8), 4, "down")
	assert_eq(EmoteRules.sector(Vector2(-80, 0), 8), 6, "left")
	assert_eq(EmoteRules.sector(Vector2(-10, -80), 8), 0, "a little left of up is still the first")
	assert_eq(EmoteRules.sector(Vector2(-60, -60), 8), 7, "up-left")
	assert_eq(EmoteRules.sector(Vector2(60, 60), 1), 0, "one emote: anywhere out of the centre")
	assert_eq(EmoteRules.sector(Vector2(60, 60), 0), -1)


func test_sector_dir_matches_sector() -> void:
	for n in [1, 4, 8]:
		for i in n:
			assert_eq(EmoteRules.sector(EmoteRules.sector_dir(i, n) * 80.0, n), i, "%d of %d" % [i, n])
