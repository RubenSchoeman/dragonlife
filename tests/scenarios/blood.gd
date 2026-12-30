extends Scenario
## Blood spatter (owner request, 2026-11-16): a hit on a dragon or an
## animal throws a burst of red pixels from it, whoever struck; a body bleeds
## at most every BloodRules.EVERY s (breath hurts every few ticks); starving
## does not bleed. Screenshot: spatter. See docs/design/fauna.md, "Blood".
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 60.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var combat := session.combat
	var fauna := session.fauna
	check(await wait_for_landing(60.0), "The dragon lands")
	fauna.paused = true
	var fwd := -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()

	# The player's dragon is hurt (by a wild dragon, an animal, the world).
	var shown := session.blood_shown
	var wild := session.add_npc_dragon(d.species, WildDragonService.NAME, d.global_position + fwd * 15.0 + Vector3.UP, 0.0,
			GrowthRules.by_id(&"adult"), NpcDragon.KIND_STILL)
	await wait_seconds(0.3)
	combat.hurt_dragon(d, 20.0, wild)
	check(session.blood_shown == shown + 1, "The player's dragon bleeds when it is hit (%d bursts)" % (session.blood_shown - shown))
	combat.hurt_dragon(d, 5.0, wild)
	check(session.blood_shown == shown + 1, "A second hit at once adds no burst (one every %.2f s per body)" % BloodRules.EVERY)
	await wait_seconds(BloodRules.EVERY + 0.1)
	combat.hurt_dragon(d, 5.0, wild)
	check(session.blood_shown == shown + 2, "after %.2f s it bleeds again" % BloodRules.EVERY)

	# The player deals damage: the wild dragon and an animal bleed.
	await wait_seconds(BloodRules.EVERY + 0.1)
	shown = session.blood_shown
	combat.hurt_dragon(wild, 20.0, d)
	check(session.blood_shown == shown + 1, "A dragon the player hits bleeds")
	var deer := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	var p := d.global_position + fwd * 8.0
	p.y = world().shape.height_at(p.x, p.z)
	var c := fauna.spawn(deer, 1.0, p)
	fauna.damage(c.id, 10.0, -d.net_id)
	check(session.blood_shown == shown + 2, "An animal the player hits bleeds")
	if world().blood != null:
		check(world().blood.active_count() >= 1, "Red pixels are flying (%d bursts)" % world().blood.active_count())
		await wait_frames(4)
		screenshot("spatter")

	# Starving hurts but does not bleed.
	await wait_seconds(BloodRules.EVERY + 0.1)
	shown = session.blood_shown
	var health := d.vitals.health.value
	d.vitals.food.value = 0.0
	await wait_seconds(1.0)
	check(d.vitals.health.value < health and session.blood_shown == shown, "Starving costs health without blood (%.1f -> %.1f)" % [health, d.vitals.health.value])
