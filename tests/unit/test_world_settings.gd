extends GutTest


func test_defaults_are_normal() -> void:
	var s := WorldSettings.new()
	assert_eq(s.preset_name(), "normal")
	assert_false(s.creative)


func test_presets() -> void:
	var s := WorldSettings.new()
	assert_true(s.apply_preset("hard"))
	assert_eq(s.preset_name(), "hard")
	assert_gt(s.hunger, 1.0)
	assert_false(s.apply_preset("nightmare"))
	s.hunger = 0.77
	assert_eq(s.preset_name(), "custom")


func test_creative_zeroes_drain_and_damage_only() -> void:
	var s := WorldSettings.new()
	s.creative = true
	s.dig_power = 2.0
	var e := s.effective()
	assert_eq(e.hunger, 0.0)
	assert_eq(e.thirst, 0.0)
	assert_eq(e.stamina_cost, 0.0)
	assert_eq(e.damage_taken, 0.0)
	assert_eq(e.dig_power, 2.0)
	assert_eq(s.hunger, 1.0, "the stored ratio is kept for when creative is turned off")


func test_set_text() -> void:
	var s := WorldSettings.new()
	assert_eq(s.set_text("thirst", "0.25"), "")
	assert_eq(s.thirst, 0.25)
	assert_ne(s.set_text("thirst", "lots"), "")
	assert_ne(s.set_text("thirst", "-1"), "")
	assert_ne(s.set_text("gravity", "2"), "")
	assert_eq(s.set_text("creative", "on"), "")
	assert_true(s.creative)


func test_dict_round_trip_ignores_bad_values() -> void:
	var s := WorldSettings.new()
	s.apply_preset("easy")
	s.creative = true
	var copy := WorldSettings.new()
	copy.from_dict(s.to_dict())
	assert_eq(copy.to_dict(), s.to_dict())
	copy.from_dict({"hunger": "x", "thirst": 5, "unknown": 1})
	assert_eq(copy.hunger, 0.5)
	assert_eq(copy.thirst, 5.0)


func test_pvp_ratio() -> void:
	var s := WorldSettings.new()
	assert_eq(s.pvp, 1.0, "PvP is on by default")
	assert_eq(s.preset_name(), "normal")
	assert_eq(s.set_text("pvp", "0"), "")
	assert_eq(s.pvp, 0.0)
	assert_eq(s.effective().pvp, 0.0)
	assert_eq(s.preset_name(), "normal", "PvP is not part of the difficulty")
	var old := WorldSettings.new()
	old.from_dict({"hunger": 2.0})
	assert_eq(old.pvp, 1.0, "a save from before PvP reads as on")
	var back := WorldSettings.new()
	back.from_dict(s.to_dict())
	assert_eq(back.pvp, 0.0, "saved with the world")


func test_xp_gain_ratio() -> void:
	var s := WorldSettings.new()
	assert_eq(s.xp_gain, 1.0)
	assert_eq(s.set_text("xp_gain", "0"), "")
	assert_eq(s.effective().xp_gain, 0.0)
	s.xp_gain = 2.0
	s.creative = true
	assert_eq(s.effective().xp_gain, 2.0, "creative mode leaves levelling alone")
	var old := WorldSettings.new()
	old.from_dict({"hunger": 1.0})
	assert_eq(old.xp_gain, 1.0, "a save from before levelling reads 1")


func test_raids_ratio() -> void:
	var s := WorldSettings.new()
	assert_eq(s.raids, 1.0)
	assert_true(s.apply_preset("easy"))
	assert_eq(s.raids, 0.5)
	assert_true(s.apply_preset("hard"))
	assert_eq(s.raids, 1.5)
	assert_eq(s.set_text("raids", "0"), "", "0 turns raids off")
	assert_eq(s.preset_name(), "custom")
	var old := WorldSettings.new()
	old.from_dict({"hunger": 1.0})
	assert_eq(old.raids, 1.0, "a save from before raids reads 1")
