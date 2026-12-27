extends GutTest
## Wet and frozen (docs/design/rpg_hud.md): StatusEffects.soak / slow_cold,
## WetRules and the owner's status copy (PlayerStatusPack).


func _ab(id: StringName) -> AbilityDef:
	return AbilityDef.load_by_id(id)


func test_soak_puts_out_burning_and_halves_new_burns() -> void:
	var fx := StatusEffects.new()
	fx.ignite(5.0, 4.0)
	assert_true(fx.is_burning())
	fx.soak(WetRules.WET_SECONDS)
	assert_false(fx.is_burning(), "getting wet puts it out")
	assert_true(fx.is_wet())
	fx.ignite(5.0, 4.0)
	assert_almost_eq(fx.burn_left, 4.0 * StatusEffects.WET_BURN, 0.001, "half as long while wet")


func test_wet_dries_with_time_and_on_lava() -> void:
	var fx := StatusEffects.new()
	fx.soak(2.0)
	fx.step(1.5)
	assert_true(fx.is_wet())
	fx.step(0.6)
	assert_false(fx.is_wet(), "dry after its time")
	fx.soak(10.0)
	fx.dry()
	assert_false(fx.is_wet())
	fx.soak(10.0)
	fx.clear()
	assert_false(fx.is_wet(), "clear (death) dries it")


func test_cold_slow_is_frozen_until_it_ends() -> void:
	var fx := StatusEffects.new()
	fx.apply(_ab(&"frost_breath"), Vector3.ZERO, Vector3.FORWARD)
	assert_true(fx.is_slowed())
	assert_true(fx.is_frozen(), "frost breath chills")
	fx.apply(_ab(&"mud_spit"), Vector3.ZERO, Vector3.FORWARD)
	assert_true(fx.is_frozen(), "stays cold while the slow lasts")
	fx.step(10.0)
	assert_false(fx.is_slowed())
	assert_false(fx.slow_cold, "the cold ends with the slow")
	fx.apply(_ab(&"mud_spit"), Vector3.ZERO, Vector3.FORWARD)
	assert_true(fx.is_slowed())
	assert_false(fx.is_frozen(), "mud only slows")


func test_content_marks_the_cold_ones() -> void:
	assert_true(_ab(&"frost_breath").chills)
	assert_true(_ab(&"hail_breath").chills)
	assert_false(_ab(&"mud_spit").chills)
	assert_true((ContentRegistry.get_def("patches", &"frost") as PatchDef).chills)
	assert_false((ContentRegistry.get_def("patches", &"mud") as PatchDef).chills)


func test_sources() -> void:
	assert_eq(WetRules.source(true, false, false, 0.0), 1, "swimming")
	assert_eq(WetRules.source(false, true, false, 0.0), 1, "wet ground")
	assert_eq(WetRules.source(false, false, false, WetRules.RAIN_WETS), 1, "rain")
	assert_eq(WetRules.source(false, false, false, WetRules.RAIN_WETS - 0.01), 0, "a drizzle")
	assert_eq(WetRules.source(true, false, true, 1.0), -1, "lava dries")
	assert_true(WetRules.ability_wets(_ab(&"water_jet")))
	assert_true(WetRules.ability_wets(_ab(&"steam_breath")))
	assert_false(WetRules.ability_wets(_ab(&"fire_breath")))


func test_rain_level() -> void:
	assert_almost_eq(WetRules.rain(0.8, 0.0, 0.0, 0.0, 10.0, -50.0), 0.8, 0.001, "open sky")
	assert_almost_eq(WetRules.rain(0.8, 0.0, 0.0, 0.0, 10.0, 6.0), 0.0, 0.001, "in a cave")
	assert_almost_eq(WetRules.rain(0.0, 0.0, 1.0, 1.0, 10.0, -5.0), 1.0, 0.001, "in a storm")
	assert_almost_eq(WetRules.rain(0.8, 1.0, 0.0, 0.0, 2000.0, -500.0), 0.0, 0.001, "over the deck")


func test_status_pack_round_trip() -> void:
	var fx := StatusEffects.new()
	fx.ignite(5.0, 3.1)
	var p := PlayerStatusPack.of(fx)
	var q := PlayerStatusPack.new()
	assert_true(q.apply_packed(p.pack()))
	assert_almost_eq(q.burn_left, 3.25, 0.001, "rounded up to quarter seconds")
	assert_eq(q.wet_left, 0.0)
	assert_false(q.is_clear())
	fx.soak(WetRules.WET_SECONDS)
	q.apply_packed(PlayerStatusPack.of(fx).pack())
	assert_eq(q.burn_left, 0.0)
	assert_almost_eq(q.wet_left, WetRules.WET_SECONDS, 0.001)
	var big := PlayerStatusPack.new()
	big.wet_left = 500.0
	q.apply_packed(big.pack())
	assert_almost_eq(q.wet_left, 63.75, 0.001, "capped")
	assert_false(q.apply_packed(PackedByteArray([1])))
