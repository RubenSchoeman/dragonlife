extends GutTest

var def := DragonDef.new()
var normal := WorldSettings.new()


func _run(v: Vitals, activity: int, seconds: float, ratios: WorldSettings = normal) -> void:
	var dt := 1.0 / 60.0
	for i in roundi(seconds * 60.0):
		v.step(activity, ratios, dt)


func test_stat_clamps_and_reports_change() -> void:
	var s := Stat.new(50.0)
	assert_eq(s.value, 50.0, "starts full")
	assert_eq(s.add(-80.0), -50.0)
	assert_true(s.is_empty())
	s.add(10.0)
	assert_almost_eq(s.fraction(), 0.2, 0.0001)


func test_starts_full_and_alive() -> void:
	var v := Vitals.new(def)
	for s in Vitals.STATS:
		assert_true(v.stat(s).is_full(), s)
	assert_false(v.dead)


func test_food_and_water_drain_at_rest() -> void:
	var v := Vitals.new(def)
	_run(v, VitalsActivity.REST, 60.0)
	assert_almost_eq(v.food.value, 100.0 - def.food_drain * 60.0, 0.05)
	assert_almost_eq(v.water.value, 100.0 - def.water_drain * 60.0, 0.05)


func test_busy_dragons_get_hungry_faster() -> void:
	var resting := Vitals.new(def)
	var flying := Vitals.new(def)
	_run(resting, VitalsActivity.REST, 30.0)
	_run(flying, VitalsActivity.GLIDE, 30.0)
	assert_lt(flying.food.value, resting.food.value)


func test_hunger_ratio_scales_drain() -> void:
	var half := WorldSettings.new()
	half.hunger = 0.5
	half.thirst = 2.0
	var v := Vitals.new(def)
	_run(v, VitalsActivity.REST, 60.0, half)
	assert_almost_eq(100.0 - v.food.value, def.food_drain * 30.0, 0.05)
	assert_almost_eq(100.0 - v.water.value, def.water_drain * 120.0, 0.05)


func test_starving_hurts_and_kills() -> void:
	var v := Vitals.new(def)
	v.food.value = 0.0
	_run(v, VitalsActivity.REST, 10.0)
	assert_almost_eq(v.health.value, 100.0 - def.starve_damage * 10.0, 0.1)
	v.water.value = 0.0
	_run(v, VitalsActivity.REST, 60.0)
	assert_true(v.dead, "starving and parched for 70 s kills")
	assert_eq(v.health.value, 0.0)


func test_dead_dragons_do_not_change() -> void:
	var v := Vitals.new(def)
	v.die()
	var food := v.food.value
	_run(v, VitalsActivity.FLAP, 5.0)
	assert_eq(v.food.value, food)
	v.reset()
	assert_false(v.dead)
	assert_true(v.health.is_full())


func test_health_regen_when_fed_costs_food() -> void:
	var v := Vitals.new(def)
	v.health.value = 50.0
	_run(v, VitalsActivity.REST, 10.0)
	assert_almost_eq(v.health.value, 50.0 + def.health_regen * 10.0, 0.1)
	assert_lt(v.food.value, 100.0 - def.food_drain * 10.0 - 0.5, "healing used food")
	var hungry := Vitals.new(def)
	hungry.health.value = 50.0
	hungry.food.value = 20.0
	_run(hungry, VitalsActivity.REST, 10.0)
	assert_eq(hungry.health.value, 50.0, "no regen while hungry")


func test_flapping_costs_stamina_until_exhausted() -> void:
	var v := Vitals.new(def)
	_run(v, VitalsActivity.FLAP, 5.0)
	assert_almost_eq(v.stamina.value, 100.0 - def.flap_stamina * 5.0, 0.1)
	_run(v, VitalsActivity.FLAP, 100.0 / def.flap_stamina)
	assert_true(v.exhausted)
	assert_true(v.stamina.is_empty())


func test_exhaustion_lasts_until_partly_recovered() -> void:
	var v := Vitals.new(def)
	v.stamina.value = 0.0
	v.exhausted = true
	v.since_spent = 0.0
	_run(v, VitalsActivity.REST, def.stamina_regen_delay * 0.5)
	assert_eq(v.stamina.value, 0.0, "regen waits a moment")
	_run(v, VitalsActivity.REST, def.stamina_regen_delay * 0.5 + 0.5)
	assert_true(v.exhausted, "still exhausted at ~10 %")
	_run(v, VitalsActivity.REST, 1.0)
	assert_false(v.exhausted, "recovered past 25 %")


func test_gliding_recovers_slower_than_resting() -> void:
	var a := Vitals.new(def)
	var b := Vitals.new(def)
	a.stamina.value = 10.0
	b.stamina.value = 10.0
	_run(a, VitalsActivity.REST, 2.0)
	_run(b, VitalsActivity.GLIDE, 2.0)
	assert_gt(a.stamina.value, b.stamina.value)
	assert_gt(b.stamina.value, 10.0)


func test_one_off_stamina_cost() -> void:
	var v := Vitals.new(def)
	v.stamina.value = def.dig_stamina * 0.5
	assert_false(v.can_spend_stamina(def.dig_stamina, normal))
	v.stamina.value = 10.0
	assert_true(v.can_spend_stamina(def.dig_stamina, normal))
	v.spend_stamina(def.dig_stamina, normal)
	assert_almost_eq(v.stamina.value, 10.0 - def.dig_stamina, 0.001)


func test_damage_taken_ratio() -> void:
	var v := Vitals.new(def)
	var hard := WorldSettings.new()
	hard.damage_taken = 1.5
	assert_almost_eq(v.damage(10.0, hard), 15.0, 0.001)
	assert_almost_eq(v.health.value, 85.0, 0.001)
	v.damage(500.0, normal)
	assert_true(v.dead)


func test_creative_changes_nothing() -> void:
	var creative := WorldSettings.new()
	creative.creative = true
	var ratios := creative.effective()
	var v := Vitals.new(def)
	_run(v, VitalsActivity.FLAP_SPRINT, 120.0, ratios)
	assert_eq(v.food.value, 100.0)
	assert_eq(v.water.value, 100.0)
	assert_eq(v.stamina.value, 100.0)
	assert_eq(v.damage(1000.0, ratios), 0.0)
	assert_false(v.dead)


func test_fall_damage() -> void:
	assert_eq(Vitals.fall_damage(def, def.fall_damage_speed - 1.0), 0.0)
	var mid := (def.fall_damage_speed + def.fall_lethal_speed) * 0.5
	assert_almost_eq(Vitals.fall_damage(def, mid), def.max_health * 0.5, 0.001, "medium speed: hurt")
	assert_almost_eq(Vitals.fall_damage(def, def.fall_lethal_speed), def.max_health, 0.001, "fast: dead")
	assert_almost_eq(Vitals.fall_damage(def, def.fall_lethal_speed * 2.0), def.max_health, 0.001)


func test_impact_speed_counts_a_dive_into_the_ground_but_not_a_glide() -> void:
	var def := DragonDef.new()
	var glide := Vector3(0.0, -def.glide_sink, -def.glide_speed)
	assert_lt(Vitals.fall_damage(def, Vitals.impact_speed(def, glide)), 0.001, "a plain glide lands safely")
	var dive := Vector3(0.0, -def.dive_sink, -def.dive_speed)
	assert_gt(Vitals.impact_speed(def, dive), def.dive_sink, "forward speed in a dive counts")
	var stoop := Vector3(0.0, -def.stoop_speed, 0.0)
	assert_almost_eq(Vitals.fall_damage(def, Vitals.impact_speed(def, stoop)), def.max_health, 0.001, "a stoop into the ground kills")


func test_pack_round_trip() -> void:
	var v := Vitals.new(def)
	v.food.value = 40.0
	v.stamina.value = 0.0
	v.exhausted = true
	v.respawn_in = 3.2
	var copy := Vitals.new(def)
	assert_true(copy.apply_packed(v.pack()))
	assert_almost_eq(copy.food.value, 40.0, 0.5)
	assert_true(copy.exhausted)
	assert_false(copy.dead)
	assert_almost_eq(copy.respawn_in, 3.2, 0.05)
	assert_false(copy.apply_packed(PackedByteArray([1, 2])))


func test_dict_round_trip() -> void:
	var v := Vitals.new(def)
	v.water.value = 12.5
	v.health.value = 70.0
	var copy := Vitals.new(def)
	copy.from_dict(v.to_dict())
	assert_almost_eq(copy.water.value, 12.5, 0.01)
	assert_almost_eq(copy.health.value, 70.0, 0.01)
	var dead := {"health": 0.0, "food": 0.0}
	copy.from_dict(dead)
	assert_false(copy.dead, "a dragon saved dead comes back alive and full")
	assert_true(copy.food.is_full())
