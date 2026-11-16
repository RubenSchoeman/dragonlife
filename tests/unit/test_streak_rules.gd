extends GutTest

var def: DragonDef


func before_each() -> void:
	def = DragonDef.new()


func after_each() -> void:
	StreakRules.strength = 1.0


func amount(h: float, turn_rate: float = 0.0, mode: int = DragonMode.AIR, dead: bool = false) -> float:
	return StreakRules.amount(def, mode, dead, h, 0.0, turn_rate)


func test_no_streaks_in_a_plain_glide_or_on_the_ground() -> void:
	assert_eq(amount(def.glide_speed), 0.0)
	assert_eq(amount(def.glide_speed * 4.0, 0.0, DragonMode.GROUND), 0.0, "running is not flying")
	assert_eq(amount(def.glide_speed * 4.0, 0.0, DragonMode.AIR, true), 0.0, "a dead dragon")


func test_fast_flight_streaks_more_the_faster() -> void:
	var some := amount(def.glide_speed * 2.4)
	assert_gt(some, 0.0)
	assert_lt(some, 1.0)
	assert_eq(amount(def.stoop_speed), 1.0, "a stoop: full streaks")


func test_a_full_banked_turn_streaks_a_slow_turn_does_not() -> void:
	var s := def.glide_speed
	var full_bank := def.gravity * tan(DragonMotion.MAX_BANK) / s
	assert_gt(amount(s, full_bank), 0.8, "a tight turn")
	assert_eq(amount(s, full_bank * 0.4), 0.0, "a gentle turn")
	assert_lt(amount(2.0, 3.0), 0.05, "turning while hovering")


func test_strength_scales_and_zero_turns_them_off() -> void:
	var plain := amount(def.glide_speed * 2.4)
	StreakRules.strength = 0.5
	assert_almost_eq(amount(def.glide_speed * 2.4), plain * 0.5, 0.0001)
	StreakRules.strength = 0.0
	assert_eq(amount(def.stoop_speed), 0.0)
