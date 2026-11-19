extends GutTest
## WeaponHand: switching weapons, swing timing, a bow's draw, a crossbow's
## reload, blocking (docs/design/human_player.md, Part C).


func _hand() -> WeaponHand:
	return WeaponHand.of([&"sword", &"spear", &"bow", &"crossbow"] as Array[StringName])


func test_carries_the_content_weapons() -> void:
	var h := _hand()
	assert_eq(h.weapons.size(), 4)
	assert_eq(h.weapon_id(), &"sword", "starts with the first")
	assert_eq(h.find(&"bow"), 2)
	assert_eq(h.find(&"axe"), -1)


func test_swing_cooldown_and_switch() -> void:
	var h := _hand()
	var sword := h.weapon()
	assert_eq(h.press(0.0).get("act"), "swing")
	assert_true(h.is_swinging(), "the swing shows")
	assert_eq(h.press(sword.swing_time * 0.5).get("why"), "too fast")
	assert_eq(h.press(sword.swing_time + 0.01).get("act"), "swing")
	h.switch(1, 5.0)
	assert_eq(h.weapon_id(), &"spear")
	assert_eq(h.press(5.0 + WeaponHand.SWITCH_TIME * 0.5).get("why"), "too fast", "a switch takes a moment")
	assert_eq(h.press(5.0 + WeaponHand.SWITCH_TIME + 0.01).get("act"), "swing")
	h.switch(-1, 10.0)
	assert_eq(h.weapon_id(), &"crossbow", "switching wraps round")


func test_bow_draw_and_release() -> void:
	var h := _hand()
	h.switch(2, 0.0)
	var bow := h.weapon()
	assert_eq(h.press(1.0).get("act"), "draw")
	assert_true(h.is_drawing())
	assert_true(h.slowed(), "drawing slows it to a walk")
	assert_eq(h.release(1.0 + bow.draw_time * 0.1).get("why"), "too short a draw")
	assert_false(h.is_drawing())
	h.press(3.0)
	h.tick(3.0 + bow.draw_time * 0.5)
	assert_almost_eq(h.draw_share(), 0.5, 0.01)
	var half := h.release(3.0 + bow.draw_time * 0.5)
	assert_eq(half.get("act"), "shoot")
	assert_almost_eq(float(half["power"]), 0.5, 0.01)
	h.press(6.0)
	var full := h.release(6.0 + bow.draw_time * 3.0)
	assert_almost_eq(float(full["power"]), 1.0, 0.001, "a draw stops at full")
	assert_almost_eq(WeaponRules.draw_power(0.5), 0.75, 0.001)


func test_crossbow_reload() -> void:
	var h := _hand()
	h.switch(3, 0.0)
	var xbow := h.weapon()
	assert_true(h.loaded)
	assert_eq(h.press(1.0).get("act"), "shoot")
	assert_false(h.loaded)
	assert_eq(h.press(1.0 + xbow.swing_time + 0.1).get("why"), "reloading")
	assert_gt(h.reload_left(), 0.0)
	assert_string_contains(h.describe(), "reloading")
	h.tick(1.0 + xbow.draw_time + 0.01)
	assert_true(h.loaded, "loaded again after draw_time")
	assert_eq(h.press(1.0 + xbow.draw_time + 0.02).get("act"), "shoot")
	assert_eq(h.release(9.0).get("why"), "not drawing", "letting go does nothing")


func test_block() -> void:
	var h := _hand()
	assert_true(h.set_block(true, 0.0), "the sword and shield block")
	assert_eq(h.press(0.1).get("why"), "blocking")
	assert_true(h.slowed())
	h.switch(2, 1.0)
	assert_false(h.blocking, "a switch lowers the guard")
	assert_false(h.set_block(true, 2.0), "a bow cannot block")
	h.press(3.0)
	h.switch(1, 3.5)
	assert_false(h.is_drawing(), "a switch cancels a draw")
	h.set_block(true, 4.0)
	assert_true(h.blocking, "the spear blocks")
	h.set_block(false, 4.1)
	assert_false(h.blocking)


func test_mounted_weapons() -> void:
	var h := WeaponHand.of([&"sword", &"spear", &"bow", &"crossbow", &"lance"] as Array[StringName])
	assert_eq(h.press(0.0).get("act"), "swing")
	h.switch(4, 1.0)
	assert_eq(h.weapon_id(), &"sword", "on foot the lance is skipped (wraps to the sword)")
	h.switch(3, 2.0)
	assert_eq(h.weapon_id(), &"crossbow")
	h.set_mounted(true, 3.0)
	assert_eq(h.weapon_id(), &"lance", "getting on with the crossbow takes up the next usable: the lance")
	h.switch(h.index + 1, 4.0)
	assert_eq(h.weapon_id(), &"sword")
	h.switch(3, 5.0)
	assert_eq(h.weapon_id(), &"lance", "mounted, the crossbow is skipped")
	assert_eq(h.press(6.0).get("act"), "couch")
	assert_true(h.couched)
	assert_false(h.slowed(), "a couched lance does not slow the horse")
	assert_true(h.describe().contains("couched"))
	h.lance_struck(6.5)
	assert_false(h.couched, "a strike raises it")
	assert_eq(h.press(6.6).get("why"), "too fast", "it couches again only after its swing time")
	assert_eq(h.press(6.5 + h.weapon().swing_time + 0.01).get("act"), "couch")
	assert_eq(h.release(9.0).get("act"), "raise")
	h.set_mounted(false, 10.0)
	assert_eq(h.weapon_id(), &"sword", "off the horse the lance is put away")
