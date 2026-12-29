extends Scenario
## Phase 18 task 4: cavalry in the garrison. A castle's riders sit the
## stable's horses in the courtyard; a dragon outside the gate brings them
## out at a gallop to strike it; they follow it far across the open ground
## (footmen stay near the castle), give up past their leash and canter
## home. A rider killed sends its horse off wild and out of the stable for
## good; one whose horse is killed fights on foot. Back after folding: the
## stable is short by both horses.
## See docs/design/horses.md, "Cavalry in the garrison".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 240.0


func _of(site: CastleSite, fauna: FaunaService) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in fauna.sim.creatures.values():
		if c.castle == site.id:
			out.append(c)
	return out


func _riders(site: CastleSite, fauna: FaunaService) -> Array[Creature]:
	var out: Array[Creature] = []
	for c in _of(site, fauna):
		if c.def is HumanDef and (c.def as HumanDef).role == &"rider":
			out.append(c)
	return out


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Holds the dragon at `p` on the ground for `seconds` (the garrison fights
## it; its health is kept full). Stops early when `until` returns true.
## With `to`, it walks there from `p` at `speed` m/s.
func _hold(p: Vector3, seconds: float, until: Callable = Callable(), to: Vector3 = Vector3.INF, speed: float = 8.0) -> float:
	var d := dragon()
	var waited := 0.0
	while waited < seconds:
		var at := p
		if to != Vector3.INF:
			at = p.move_toward(Vector3(to.x, p.y, to.z), speed * waited)
		var g := world().shape.height_at(at.x, at.z)
		d.global_position = Vector3(at.x, maxf(g, 0.0) + 0.3, at.z)
		d.motion.velocity = Vector3.ZERO
		d.vitals.health.fill()
		await wait_seconds(0.2)
		waited += 0.2
		if until.is_valid() and until.call():
			break
	return waited


func run() -> void:
	var w := world()
	var d := dragon()
	var fauna := main().session.fauna
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	DebugConsole.execute("fauna off")
	var site: CastleSite = null
	for s in w.castle_sites().near(d.global_position, 6000.0):
		if s.def.garrison.has(&"rider") and (site == null or _flat(s.centre, d.global_position) < _flat(site.centre, d.global_position)):
			site = s
	check(site != null, "A castle with riders nearby")
	if site == null:
		return
	note("site", site.describe())
	var l := site.layout()
	var out := (site.transform().basis * l.gate_out).normalized()
	out.y = 0.0
	out = out.normalized()
	var near := site.centre + out * 250.0
	DebugConsole.execute("tp %f %f" % [near.x, near.z])
	await wait_for_landing(30.0)
	await wait_seconds(1.5)
	DebugConsole.execute("killall")  # wild animals out of the way (the garrison stays)
	await wait_seconds(1.5)

	# In the courtyard, seated.
	var riders := _riders(site, fauna)
	var g: CastleGarrison = fauna.garrisons.garrison_of(site)
	note("garrison", g.describe())
	check(riders.size() == int(site.def.garrison[&"rider"]), "The castle's riders are there (%d)" % riders.size())
	for c in riders:
		var horse := fauna.sim.get_creature(c.mount_id)
		check(horse != null and horse.castle == site.id, "%s sits a horse of the stable" % c.describe())
		check(site.covers(c.position.x, c.position.z), "%s is in the castle" % c.describe())
	var stalled := 0
	var mounted_men := 0
	for c in _of(site, fauna):
		if c.def.id == CastleGarrison.HORSE and c.mount_id == 0:
			stalled += 1
		if c.def is HumanDef and (c.def as HumanDef).mounted:
			mounted_men += 1
	check(stalled == site.def.stable - mounted_men, "The other horses stand in the stable (%d)" % stalled)
	if riders.is_empty():
		return
	if not is_headless():
		var cam := camera()
		cam.global_position = riders[0].position + Vector3(6.0, 4.0, 6.0)
		cam.aim_at(riders[0].position)
		await wait_frames(10)
		main().set_freecam(false)

	# A dragon 60 m out of the gate: the riders gallop out and strike it.
	var gate := HumanBrain.gate_point(site, 60.0)
	var top := {"v": 0.0}  # (a lambda takes a float by value)
	var hit_by := {}
	var t := await _hold(gate, 40.0, func() -> bool:
		for c in riders:
			var horse := fauna.sim.get_creature(c.mount_id)
			if horse != null:
				top["v"] = maxf(float(top["v"]), horse.speed)
			if c.state == Creature.State.ATTACK and c.mount_id != 0:
				hit_by[c.id] = true
		return hit_by.size() == riders.size())
	note("sally", {"seconds": t, "top_speed": top["v"], "riders": riders.map(func(c: Creature) -> String: return c.describe())})
	check(float(top["v"]) > 12.0, "They gallop out (%.1f m/s)" % float(top["v"]))
	check(hit_by.size() == riders.size(), "Every rider reached the dragon from the saddle (%d of %d, %.0f s)" % [hit_by.size(), riders.size(), t])
	if not is_headless():
		var cam := camera()
		cam.global_position = gate + out * 14.0 + Vector3.UP * 6.0 + out.cross(Vector3.UP) * 8.0
		cam.aim_at(gate + Vector3.UP * 1.5)
		for i in 10:
			d.vitals.health.fill()
			await wait_frames(1)
		main().set_freecam(false)

	# It runs off ~190 m across dry ground: the riders follow, footmen do not.
	var run := _open_direction(w, gate, out)
	check(run != Vector3.ZERO, "There is open dry ground beyond the gate")
	var far := gate + run * 190.0
	var with_it := {"n": 0}
	var lead := 190.0 / 8.0
	t = await _hold(gate, lead + 25.0, func() -> bool:
		with_it["n"] = 0
		for c in riders:
			if c.mount_id != 0 and _flat(c.position, far) < 12.0:
				with_it["n"] = int(with_it["n"]) + 1
		return int(with_it["n"]) == riders.size(), far, 8.0)
	var followed := int(with_it["n"])
	var footmen_out := 0.0
	for c in _of(site, fauna):
		if c.def.id == &"footman":
			footmen_out = maxf(footmen_out, _flat(c.position, site.centre))
	note("far", {"seconds": t, "riders": riders.map(func(c: Creature) -> String: return c.describe()), "footmen_out_m": footmen_out})
	check(followed == riders.size(), "The riders follow it %.0f m from the castle (%d of %d, %.0f s)" % [_flat(far, site.centre), followed, riders.size(), t])
	check(footmen_out < 200.0, "Footmen stay nearer home (farthest %.0f m)" % footmen_out)

	# 700 m out: past their leash, they canter home.
	var gone := gate + run * 650.0
	var before := {}
	for c in riders:
		before[c.id] = _flat(c.position, site.centre)
	await _hold(gone, 12.0)
	var home := 0
	var speeds := PackedFloat32Array()
	for c in riders:
		speeds.append(c.speed)
		if _flat(c.position, site.centre) < float(before[c.id]) - 20.0 and c.state in [Creature.State.PATROL, Creature.State.IDLE]:
			home += 1
	note("home", {"riders": riders.map(func(c: Creature) -> String: return c.describe()), "speeds": speeds})
	check(home == riders.size(), "Past their leash they ride home (%d of %d)" % [home, riders.size()])

	# Kill a rider: its horse is wild and gone from the stable. Kill the
	# other's horse: that rider fights on foot.
	var horses_before := g.count(CastleGarrison.HORSE)
	var r0 := riders[0]
	var h0 := fauna.sim.get_creature(r0.mount_id)
	fauna.damage(r0.id, 1.0e6, -d.net_id)
	await wait_seconds(1.5)
	check(h0 != null and h0.is_alive() and h0.castle == &"", "A dead rider's horse goes wild")
	check(h0 == null or not fauna.garrisons.live_of(site.id).has(h0.id), "and leaves the castle's live list")
	check(g.count(CastleGarrison.HORSE) == horses_before - 1, "The stable has one fewer (%d)" % g.count(CastleGarrison.HORSE))
	check(g.count(&"rider") == riders.size() - 1, "and the castle one rider fewer")
	if riders.size() > 1:
		var r1 := riders[1]
		var h1 := fauna.sim.get_creature(r1.mount_id)
		if h1 != null:
			fauna.damage(h1.id, 1.0e6, -d.net_id)
		check(r1.is_alive() and r1.mount_id == 0, "Its horse dead, the other rider is on foot")
		check(g.count(CastleGarrison.HORSE) == horses_before - 2, "The stable has two fewer (%d)" % g.count(CastleGarrison.HORSE))

	# Away and back: the riders left take the horses left.
	var away := site.centre + out * 2000.0
	DebugConsole.execute("tp %f %f" % [away.x, away.z])
	await wait_seconds(2.5)
	check(_of(site, fauna).is_empty(), "Far away, the garrison is folded")
	DebugConsole.execute("tp %f %f" % [near.x, near.z])
	await wait_seconds(2.5)
	riders = _riders(site, fauna)
	var mounted := 0
	for c in riders:
		mounted += 1 if c.mount_id != 0 else 0
	var horses := 0
	for c in _of(site, fauna):
		if c.def.id == CastleGarrison.HORSE:
			horses += 1
	note("back", {"garrison": g.describe(), "riders": riders.size(), "mounted": mounted, "horses": horses})
	check(riders.size() == int(site.def.garrison[&"rider"]) - 1, "Back: one rider fewer (%d)" % riders.size())
	check(mounted == mini(riders.size(), g.count(CastleGarrison.HORSE)), "each on a horse while there are horses (%d)" % mounted)
	check(horses == g.count(CastleGarrison.HORSE), "and the stable is two horses short (%d)" % horses)
	DebugConsole.execute("killall")


## A heading near `prefer` along which the ground is dry and gentle for
## 200 m from `from` (ZERO = none).
func _open_direction(w: World, from: Vector3, prefer: Vector3) -> Vector3:
	var base := atan2(-prefer.x, -prefer.z)
	for i in 16:
		var a := base + TAU * float((i + 1) / 2) / 16.0 * (1.0 if i % 2 == 0 else -1.0)
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var ok := true
		var last := w.shape.height_at(from.x, from.z)
		for k in range(1, 21):
			var p := from + dir * 10.0 * k
			var h := w.shape.height_at(p.x, p.z)
			if w.shape.water_depth_at(p.x, p.z) > 0.0 or absf(h - last) > 4.0:
				ok = false
				break
			last = h
		if ok:
			return dir
	return Vector3.ZERO
