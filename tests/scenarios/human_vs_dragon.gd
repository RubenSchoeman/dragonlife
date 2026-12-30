extends Scenario
## Phase 22 part E: a human player against dragons. With the bow it kills
## a still NPC juvenile in about the arrows the balance table says (and gets
## the dragon kill XP); a still NPC adult's bite, claw and fire breath hurt
## it (it burns on after), a raised shield takes most of a bite, mounted the
## horse takes most of a claw, an earth adult's rock spit hits it; whole
## days give it XP; the adult kills it (the NPC counts the kill) and it
## comes back at a castle gate with its XP.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const BODY := "human"


func timeout_seconds() -> float:
	return 180.0


func _peer() -> int:
	return main().session.multiplayer.get_unique_id()


func _do(what: String, extra: Dictionary = {}) -> String:
	var intent := extra.duplicate()
	intent["do"] = what
	return main().session.weapons.apply(_peer(), intent)


func run() -> void:
	var session := main().session
	var h := body() as HumanBody
	check(h != null, "The player plays a human")
	if h == null:
		return
	check(await _wait_grounded(h, 40.0), "It stands on the ground")
	DebugConsole.execute("garrison off")
	var site := world().castle_sites().nearest(h.global_position, 400.0)
	var spot := _dry_spot(h.global_position, site.centre if site != null else h.global_position)
	DebugConsole.execute("tp %f %f" % [spot.x, spot.z])
	check(await _wait_grounded(h, 30.0), "Out on open ground")
	await wait_seconds(0.5)

	# --- The bow against a still juvenile, 15 m off -------------------------
	var table := {}
	for r in BalanceTable.humans(DragonDef.load_by_id(&"fire")):
		table[r["stage"]] = r
	_do("switch", {"index": 2})
	await wait_seconds(WeaponHand.SWITCH_TIME + 0.1)
	DebugConsole.execute("npc fire juvenile 15")
	var juvenile := _last_npc()
	check(juvenile != null, "A still juvenile stands 15 m off")
	if juvenile == null:
		return
	var xp := h.experience.xp
	var bow := WeaponDef.by_id(&"bow")
	var arrows := 0
	var t0 := game_msec()
	var size := juvenile.stage.size
	var jid := juvenile.net_id
	var dragons := session.dragons
	var gone := func() -> bool: return not dragons.has(jid) or (dragons[jid] as Dragon).vitals.dead
	while not gone.call() and arrows < 15:
		_aim(h, _upper(juvenile), bow)
		_do("press")
		await wait_seconds(bow.draw_time + 0.05)
		if gone.call():
			break
		_aim(h, _upper(juvenile), bow)
		var r := _do("release")
		if r.begins_with("shot"):
			arrows += 1
		await wait_seconds(bow.swing_time + 0.6)  # the arrow flies
	var shot_s := (game_msec() - t0) / 1000.0
	note("juvenile_arrows", arrows)
	note("juvenile_seconds", shot_s)
	check(gone.call(), "The arrows kill the juvenile (%d shot)" % arrows)
	check(arrows >= int(table[&"juvenile"]["arrows"]) and arrows <= int(table[&"juvenile"]["arrows"]) + 2,
			"in about the arrows the balance table says (%d, table %d)" % [arrows, table[&"juvenile"]["arrows"]])
	var want_xp := LevelRules.dragon_kill_xp(size) * session.settings.xp_gain
	check(h.experience.xp >= xp + want_xp - 0.01, "Killing it gives the dragon kill XP (%.0f -> %.0f, want +%.0f)" % [xp, h.experience.xp, want_xp])
	DebugConsole.execute("npc clear")

	# --- A still adult: bite, claw, shield, breath, mounted -----------------
	DebugConsole.execute("npc fire adult 15")
	var adult := _last_npc()
	var npc := session.npc_of(adult) if adult != null else null
	check(npc != null, "A still adult stands there")
	if npc == null:
		return
	await wait_seconds(1.0)
	var full := h.vitals.health.max_value
	_in_front(h, adult)
	check(session.combat.bite_would_reach_human(adult, h), "Its teeth reach the human in front of it")
	var before := h.vitals.health.value
	var bit := session.combat.npc_bite(npc)
	var lost := before - h.vitals.health.value
	note("bite", [bit, lost])
	check(absf(lost - adult.def.bite_damage) < 0.5, "Its bite takes its bite damage from the human (%s, %.1f)" % [bit, lost])
	await wait_seconds(adult.def.bite_cooldown + 0.6)
	_in_front(h, adult)
	before = h.vitals.health.value
	var clawed := session.combat.npc_claw(npc)
	lost = before - h.vitals.health.value
	note("claw", [clawed, lost])
	check(absf(lost - adult.def.claw_damage) < 0.5, "Its claw takes its claw damage (%s, %.1f)" % [clawed, lost])

	# Behind a raised shield (the sword's), facing the dragon.
	h.vitals.health.set_value(full)
	_do("switch", {"index": 0})
	await wait_seconds(WeaponHand.SWITCH_TIME + 0.1)
	_in_front(h, adult)
	_do("block", {"on": true})
	check(h.hand.blocking, "It raises the shield")
	var blocked := session.combat.blocked
	before = h.vitals.health.value
	await wait_seconds(adult.def.bite_cooldown + 0.1)
	_in_front(h, adult)
	session.combat.npc_bite(npc)
	lost = before - h.vitals.health.value
	note("shield_bite", lost)
	check(session.combat.blocked == blocked + 1 and lost < adult.def.bite_damage * 0.5,
			"The shield takes most of the bite (%.1f of %.0f)" % [lost, adult.def.bite_damage])
	_do("block", {"on": false})

	# Fire breath: it hurts while it lasts and the human burns on after.
	# A still NPC breathes straight ahead: the human stands where that reaches.
	h.vitals.health.set_value(full)
	var reached := false
	for i in 20:
		_in_front(h, adult, 1.5 + i * 0.5)
		var origin := AbilityRules.mouth(adult.def, adult.global_position, adult.motion.yaw)
		var dir := AbilityRules.aim(adult.motion.yaw, adult.motion.yaw, 0.0)
		if AbilityRules.in_cone(adult.ability, origin, dir, h.hit_centre(), h.hit_radius()):
			reached = true
			note("breath_gap", 1.5 + i * 0.5)
			break
	check(reached, "A spot the breath reaches")
	before = h.vitals.health.value
	adult.breathing = true
	await wait_seconds(1.0)
	adult.breathing = false
	var after_breath := h.vitals.health.value
	var player: NetPlayer = session.players[_peer()]
	note("breath_lost", before - after_breath)
	check(before - after_breath > 8.0, "A second of fire breath burns it (%.1f)" % (before - after_breath))
	check(player.effects.is_burning(), "It is set burning")
	await wait_seconds(1.0)
	note("burn_lost", after_breath - h.vitals.health.value)
	check(h.vitals.health.value < after_breath, "and burns on after the breath (%.1f)" % (after_breath - h.vitals.health.value))
	player.effects.clear()

	# Mounted: most of a claw falls on the horse.
	h.vitals.health.set_value(full)
	DebugConsole.execute("ride horse")
	var on := DebugConsole.execute("ride on")
	check(h.is_mounted(), "It gets on a horse (%s)" % on)
	if h.is_mounted():
		await wait_seconds(adult.def.claw_cooldown + 0.1)
		_in_front(h, adult)
		var horse_before := h.horse_health
		before = h.vitals.health.value
		session.combat.npc_claw(npc)
		var horse_lost := horse_before - h.horse_health
		lost = before - h.vitals.health.value
		note("mounted_claw", [horse_lost, lost])
		check(horse_lost > lost * 1.5 and absf(horse_lost + lost - adult.def.claw_damage) < 0.5,
				"The horse takes most of the claw (horse %.1f, rider %.1f)" % [horse_lost, lost])
		DebugConsole.execute("ride off")
	DebugConsole.execute("npc clear")

	# An earth adult's rock spit, 7–10 m off along a line no forest trunk
	# or bump of ground stands in (a rock that meets a trunk stops there).
	h.vitals.health.set_value(full)
	DebugConsole.execute("npc earth adult 15")
	var earth := _last_npc()
	var enpc := session.npc_of(earth) if earth != null else null
	if enpc != null:
		await wait_seconds(1.0)
		var clear := await _clear_shot(h, earth)
		check(clear, "A clear line from the earth adult to the human")
		var origin := AbilityRules.mouth(earth.def, earth.global_position, earth.motion.yaw)
		var to := h.hit_centre() - origin
		earth.input.look_yaw = atan2(-to.x, -to.z)
		earth.input.look_pitch = AbilityRules.lob_pitch(earth.ability, to)
		before = h.vitals.health.value
		var spat := session.abilities.npc_shoot(enpc)
		await wait_seconds(2.0)
		note("rock_spit", [spat, before - h.vitals.health.value])
		check(spat == "shot" and h.vitals.health.value < before, "Its rock spit hits the human (%s, %.1f)" % [spat, before - h.vitals.health.value])
	DebugConsole.execute("npc clear")

	# Whole days alive give XP.
	h.vitals.health.set_value(full)
	xp = h.experience.xp
	h.days = 0.9999
	await wait_seconds(1.0)
	note("days", h.days)
	check(h.experience.xp >= xp + LevelRules.days_xp(1) * session.settings.xp_gain - 0.01, "A whole day alive gives XP (%.0f -> %.0f)" % [xp, h.experience.xp])

	# The adult kills it; it keeps its XP and comes back at a castle gate.
	DebugConsole.execute("npc fire adult 15")
	adult = _last_npc()
	npc = session.npc_of(adult) if adult != null else null
	if npc == null:
		return
	await wait_seconds(1.0)
	xp = h.experience.xp
	var kills := npc.kills
	for i in 10:
		if h.vitals.dead:
			break
		_in_front(h, adult)
		session.combat.npc_bite(npc)
		await wait_seconds(adult.def.bite_cooldown + 0.1)
	check(h.vitals.dead, "The adult's bites kill the human")
	check(npc.kills == kills + 1, "The NPC counts the kill (%d)" % npc.kills)
	check(await _wait_until(func() -> bool: return not h.vitals.dead, Session.RESPAWN_SECONDS + 5.0), "It comes back")
	check(absf(h.experience.xp - xp) < 0.01, "with its XP (%.0f)" % h.experience.xp)
	check(h.days < 0.01, "its days counted again (%.3f)" % h.days)
	if site != null:
		check(h.global_position.distance_to(site.centre) < 200.0, "at a castle gate (%.0f m from %s)" % [h.global_position.distance_to(site.centre), site.id])
	DebugConsole.execute("npc clear")


## Turns `d` and puts the human in front of it until nothing (a forest
## trunk, the ground) stands on the straight line from its mouth to the
## human. Returns whether such a spot was found.
func _clear_shot(h: HumanBody, d: Dragon) -> bool:
	var yaw0 := d.motion.yaw
	var trees := main().session.combat.trees
	var shape := world().shape
	for i in 12:
		for gap: float in [9.0, 7.0]:
			d.motion.yaw = yaw0 + TAU * i / 12.0
			d.rotation.y = d.motion.yaw
			_in_front(h, d, gap)
			await wait_physics_frames(2)
			var origin := AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
			var to := h.hit_centre() - origin
			var ray: Array[Vector3] = [origin, to.normalized()]
			if trees != null and trees.trunk_hit(ray, to.length()) < INF:
				continue
			var low := false
			for k in range(1, 10):
				var p := origin + to * (k / 10.0)
				low = low or p.y < shape.height_at(p.x, p.z) + 0.3
			if not low:
				note("rock_spit_gap", [i, gap])
				return true
	return false


## The upper half of a dragon's body (over a bump in the ground).
func _upper(d: Dragon) -> Vector3:
	return CombatRules.dragon_centre(d.def, d.global_position) + Vector3.UP * CombatRules.dragon_radius(d.def) * 0.5


func _last_npc() -> Dragon:
	var out: Dragon = null
	for npc: NpcDragon in main().session.npcs.values():
		out = npc.dragon
	return out


## Puts the human `gap` m in front of `d`'s mouth, on the ground, facing it.
func _in_front(h: HumanBody, d: Dragon, gap := 0.8) -> void:
	var forward := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
	var mouth := d.mouth()
	var at := Vector3(mouth.x, 0.0, mouth.z) + forward * gap
	var ground := main().session.combat.ground_below(Vector3(at.x, mouth.y + 3.0, at.z))
	var to := d.global_position - ground
	var yaw := atan2(-to.x, -to.z)
	h.teleport(ground, yaw)
	h.input.look_yaw = yaw
	h.input.look_pitch = 0.0


func _aim(h: HumanBody, target: Vector3, weapon: WeaponDef) -> void:
	var from := h.global_position + Vector3.UP * h.def.height * 0.88
	var to := target - from
	var d := Vector2(to.x, to.z).length()
	var g := weapon.missile_def().gravity
	h.input.look_yaw = atan2(-to.x, -to.z)
	h.input.look_pitch = atan2(to.y, d) + g * d / (2.0 * weapon.missile_speed * weapon.missile_speed)


## Dry, gentle ground 250–400 m from the castle (`centre`).
func _dry_spot(from: Vector3, centre: Vector3) -> Vector3:
	var shape := world().shape
	for r: float in [300.0, 250.0, 350.0, 400.0]:
		for i in 24:
			var a := TAU * i / 24.0
			var p := centre + Vector3(cos(a), 0.0, sin(a)) * r
			var hgt := shape.height_at(p.x, p.z)
			var flat := true
			for o: Vector2 in [Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]:
				var h2 := shape.height_at(p.x + o.x, p.z + o.y)
				flat = flat and absf(h2 - hgt) < 6.0 and h2 > TerrainShape.SEA_LEVEL + 3.0
			if hgt > TerrainShape.SEA_LEVEL + 3.0 and flat:
				return p
	return from


func _wait_grounded(h: HumanBody, seconds: float) -> bool:
	# Wall-clock: after a `tp` the ground's collision loads in real time,
	# which fast game time outruns.
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if h.is_grounded():
			return true
	return false


func _wait_until(condition: Callable, seconds: float) -> bool:
	for i in roundi(seconds * 60.0):
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()
