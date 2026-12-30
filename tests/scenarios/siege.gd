extends Scenario
## Phase 17 task 4: a castle fights back. An adult dragon circles the big
## castle (6 archers on the walls, 2 crewed catapults) 90 m out and 25 m
## up, first slowly, then at full sprint. Slow, arrows and stones hit it
## often; fast, most arrows miss (a sprinting dragon crossing the archers'
## view is hard to follow) and a stone lands only now and then. The fast
## checks use the mean of FAST_LAPS laps: one lap's random archers and
## stones made them flaky under load (owner's pick 2026-12-30). With a
## renderer: the castle shooting at the circling dragon.
## See docs/design/siege.md, "Balance (task 4)".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const RADIUS := 90.0
const HEIGHT := 25.0
const LAP_SECONDS := 45.0
## Fast laps averaged for the fast checks.
const FAST_LAPS := 2


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var w := world()
	var d := dragon()
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	var site: CastleSite = null
	for s in w.castle_sites().near(d.global_position, 6000.0):
		if s.def.catapults > 0 and (site == null or s.centre.distance_to(d.global_position) < site.centre.distance_to(d.global_position)):
			site = s
	check(site != null, "A castle with catapults nearby")
	if site == null:
		return
	note("site", site.describe())
	var start := site.centre + Vector3(RADIUS, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [start.x, start.z])
	await wait_for_landing(30.0)
	await wait_seconds(1.5)
	note("garrison", DebugConsole.execute("garrison"))

	var slow := await _lap(site, d.def.flap_speed * 0.5)
	note("slow", slow)
	var laps: Array[Dictionary] = []
	for i in FAST_LAPS:
		var lap := await _lap(site, d.def.flap_sprint_speed)
		note("fast_%d" % i, lap)
		laps.append(lap)
	var fast := _mean(laps)
	note("fast", fast)
	d.autopilot = null

	check(slow["arrows"] >= 10, "The archers shoot at a slow circler (%d arrows)" % slow["arrows"])
	check(slow["stones"] >= 2, "The catapults throw at it (%d stones)" % slow["stones"])
	check(slow["lost"] > 15.0, "Circling slowly hurts (%.0f health in %.0f s)" % [slow["lost"], LAP_SECONDS])
	check(fast["arrows"] >= 10, "They shoot at a fast one too (%d arrows)" % roundi(fast["arrows"]))
	check(fast["arrow_rate"] < slow["arrow_rate"] * 0.6, "but most arrows miss it (%.0f %% vs %.0f %% slow)" % [fast["arrow_rate"] * 100.0, slow["arrow_rate"] * 100.0])
	check(fast["arrow_lost"] < slow["arrow_lost"] * 0.6, "Arrows take far less of a fast one (%.0f vs %.0f)" % [fast["arrow_lost"], slow["arrow_lost"]])
	check(fast["lost"] < d.vitals.health.max_value * 0.6, "A fast circle is survivable, even with a stone (%.0f health a lap)" % fast["lost"])
	DebugConsole.execute("killall")


## Circles the castle at `speed` for LAP_SECONDS (after settling onto the
## circle); returns arrows and stones shot, the hit rate and health lost.
func _lap(site: CastleSite, speed: float) -> Dictionary:
	var d := dragon()
	var stats := main().session.abilities.stats
	var flight := CircleFlight.new(site.centre, RADIUS, speed, HEIGHT)
	flight.floor_y = site.base
	d.autopilot = flight
	# Settle onto the circle and height first, unhurt.
	var settle := 0.0
	while settle < 6.0:
		await wait_seconds(0.25)
		settle += 0.25
		d.vitals.health.fill()
	var held0 := d.waiting_ticks
	var shots0 := int(stats.get("human_shots", 0))
	var hits0 := int(stats.get("human_hits", 0))
	var stones := {}
	var lost := 0.0
	var stone_hits := 0
	var drops: Array[float] = []
	var last := d.vitals.health.value
	var waited := 0.0
	var pic := false
	while waited < LAP_SECONDS:
		await wait_seconds(0.1)
		waited += 0.1
		var now := d.vitals.health.value
		if now < last:
			lost += last - now
			drops.append(snappedf(last - now, 0.1))
			if last - now > 15.0:
				stone_hits += 1
		if now < d.vitals.health.max_value * 0.4:
			d.vitals.health.fill()  # it must not die here
		last = d.vitals.health.value
		for p: Projectile in main().session.abilities.projectiles.values():
			if p.ability.id == &"catapult_stone":
				stones[p.id] = true
		if not is_headless() and not pic and waited > 10.0:
			pic = true
			var cam := camera()
			cam.global_position = site.centre + Vector3(0.0, 70.0, 0.0) + (d.global_position - site.centre).normalized() * -40.0
			cam.aim_at(d.global_position)
			await wait_frames(10)
			await screenshot("circle_%d" % int(speed))
			main().set_freecam(false)
	# The last shots land.
	await wait_seconds(3.0)
	var now := d.vitals.health.value
	if now < last:
		lost += last - now
		drops.append(snappedf(last - now, 0.1))
		if last - now > 15.0:
			stone_hits += 1
	var arrow_hits := 0
	var arrow_lost := 0.0
	for x in drops:
		if x <= 15.0:
			arrow_hits += 1
			arrow_lost += x
	var shots := int(stats.get("human_shots", 0)) - shots0
	var hits := int(stats.get("human_hits", 0)) - hits0
	return {"speed": speed, "shots": shots, "hits": hits, "stones": stones.size(), "stone_hits": stone_hits, "drops": drops,
			"arrows": shots - stones.size(), "rate": float(hits) / maxf(shots, 1.0), "lost": lost,
			"arrow_rate": float(arrow_hits) / maxf(shots - stones.size(), 1.0), "arrow_lost": arrow_lost,
			"held_ticks": d.waiting_ticks - held0}


## The mean of several laps: counts and health per lap, hit rates over all
## the laps' shots together.
func _mean(laps: Array[Dictionary]) -> Dictionary:
	var n := float(laps.size())
	var out := {"laps": laps.size(), "shots": 0.0, "hits": 0.0, "stones": 0.0, "stone_hits": 0.0, "arrows": 0.0,
			"lost": 0.0, "arrow_lost": 0.0, "held_ticks": 0}
	var arrow_hits := 0
	for lap in laps:
		for k in ["shots", "hits", "stones", "stone_hits", "arrows", "lost", "arrow_lost"]:
			out[k] += float(lap[k]) / n
		out["held_ticks"] += int(lap["held_ticks"])
		for x: float in lap["drops"]:
			if x <= 15.0:
				arrow_hits += 1
	out["rate"] = out["hits"] / maxf(out["shots"], 1.0)
	out["arrow_rate"] = float(arrow_hits) / n / maxf(out["arrows"], 1.0)
	return out
