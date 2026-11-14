extends GutTest
## NpcDragon: the server's record of a dragon nobody plays. Its health is a
## Vitals bar that only damage lowers, burning hurts it, frost and water
## reach its pilot, and it remembers who hurt it.
## See docs/design/npc_dragons.md, "Dragons hurt dragons".

const DT := 1.0 / 60.0


func _npc() -> NpcDragon:
	return NpcDragon.new(null, Vitals.new(DragonDef.load_by_id(&"fire")))


func test_hurt_remembers_the_attacker() -> void:
	var npc := _npc()
	assert_almost_eq(npc.hurt(30.0, 7), 30.0, 0.001)
	assert_almost_eq(npc.vitals.health.value, npc.vitals.health.max_value - 30.0, 0.001)
	assert_eq(npc.last_attacker, 7)
	assert_eq(npc.hits, 1)
	assert_false(npc.step(DT), "alive")


func test_world_ratios_do_not_reach_it() -> void:
	var npc := _npc()
	var creative := WorldSettings.new()
	creative.creative = true
	assert_eq(npc.vitals.damage(10.0, creative.effective()), 0.0, "a player in creative mode takes nothing")
	assert_almost_eq(npc.hurt(10.0), 10.0, 0.001, "an NPC dragon takes it all")


func test_health_comes_back_when_left_alone() -> void:
	var npc := _npc()
	npc.hurt(50.0, 3)
	var after_hit := npc.vitals.health.value
	for i in int((NpcDragon.REGEN_WAIT - 1.0) / DT):
		npc.step(DT)
	assert_almost_eq(npc.vitals.health.value, after_hit, 0.001, "not right after a hit")
	for i in int(11.0 / DT):
		npc.step(DT)
	assert_almost_eq(npc.vitals.health.value, after_hit + 10.0 * npc.vitals.def.health_regen, 0.2, "then at the species' regen rate")
	var food := npc.vitals.food.value
	assert_eq(food, npc.vitals.food.max_value, "and nothing else drains")


func test_burning_hurts_and_kills() -> void:
	var npc := _npc()
	var fire := AbilityDef.load_by_id(&"fire_breath")
	npc.effects.apply(fire, Vector3.ZERO, Vector3.FORWARD, -9, 1.0)
	for i in 30:
		npc.step(DT)
	assert_almost_eq(npc.vitals.health.max_value - npc.vitals.health.value, fire.effect_strength * 0.5, 0.2, "half a second of burning")
	assert_eq(npc.last_attacker, 9, "the dragon that set it alight")
	npc.vitals.health.set_value(0.5)
	npc.effects.apply(fire, Vector3.ZERO, Vector3.FORWARD, -9, 1.0)
	var dead := false
	for i in 60:
		dead = npc.step(DT) or dead
	assert_true(dead and npc.vitals.dead, "it burns to death")


func test_slow_and_push_reach_its_pilot() -> void:
	var npc := _npc()
	npc.pilot = NpcPilot.new(npc.vitals.def, CreatureTerrain.new())
	npc.effects.apply(AbilityDef.load_by_id(&"frost_breath"), Vector3.ZERO, Vector3.FORWARD)
	npc.effects.apply(AbilityDef.load_by_id(&"water_jet"), Vector3.ZERO, Vector3.FORWARD)
	npc.step(DT)
	assert_lt(npc.pilot.speed_factor, 0.5, "slowed by frost")
	assert_gt(npc.pilot.knock.length(), 1.0, "pushed by the jet")
	assert_lt(npc.pilot.knock.z, 0.0, "along it")
	for i in 60 * 10:
		npc.step(DT)
	assert_eq(npc.pilot.speed_factor, 1.0, "it wears off")
	assert_eq(npc.pilot.knock, Vector3.ZERO)
