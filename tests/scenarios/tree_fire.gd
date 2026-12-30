extends AbilityScenario
## Owner request 2026-12-30: all trees can catch fire and have a charred
## version. A fire dragon breathes at one tree of every kind (the test
## level's arboretum, its oak and a grove pine) until it burns; burnt down,
## each leaves the charred wood of its own kind. The redwood is also lit from
## the air at its crown. With a renderer: pictures of the arboretum burnt.
const TEST_LEVEL := true
const FAST := true
const TAGS := ["visual"]

const START_STAGE := &"adult"
## Breaths (1 s) a tree may take to catch: the wettest have a small chance each.
const MOST_BREATHS := 25


func timeout_seconds() -> float:
	return 400.0


func run() -> void:
	var d := dragon()
	var s := session()
	var field := s.fires.field
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	check(d.ability.id == &"fire_breath", "A fire dragon breathes fire")
	s.fauna.paused = true
	DebugConsole.execute("weather clear now")
	field.rain_at = func(_p: Vector3) -> float: return 0.0
	DebugConsole.execute("fire spread 0")

	var kinds: Array[FloraDef] = []
	for def: FloraDef in ContentRegistry.all("flora"):
		if def.climbable:
			kinds.append(def)
	var breaths := {}
	var arboretum: Array[Dictionary] = []
	for def in kinds:
		var tree := placed_plant(def.id)
		check(not tree.is_empty(), "A %s on the test level" % def.id)
		if tree.is_empty():
			continue
		var base: Vector3 = tree["position"]
		if base.distance_to(Vector3(-516.0, base.y, 940.0)) < 120.0:
			arboretum.append(tree)
		breaths[def.id] = await _burn(tree, 1.5)
	note("breaths_to_light", breaths)

	# A giant from the air: grown back, lit at its crown.
	var redwood := placed_plant(&"redwood")
	field.burnt.erase(redwood["key"])
	var foot: Vector3 = redwood["position"]
	var up := 30.0
	s.teleport_local(foot + Vector3(0.0, up, 11.0))
	await wait_physics_frames(2)
	d.vitals.energy.value = d.vitals.energy.max_value
	var now := s.server_seconds()
	var tries := 0
	while not field.is_burning(redwood["key"]) and tries < 200:
		s.fires.breath(d, d.ability, foot + Vector3(0.0, up, 9.0), Vector3.FORWARD)
		tries += 1
	check(field.is_burning(redwood["key"]), "A breath %.0f m up lights the redwood's crown" % up)
	_end_fires(now)
	await wait_seconds(2.0)

	if is_headless():
		return
	for def in kinds:
		check(s.fires.view.charred_of(def.id) == 1, "The burnt %s stands charred (%d)" % [def.id, s.fires.view.charred_of(def.id)])
	var cam := camera()
	cam.global_position = foot + Vector3(84.0, 24.0, 165.0)
	cam.look_at(foot + Vector3(84.0, 12.0, 0.0))
	await wait_seconds(4.0)
	await screenshot("all")
	for tree in arboretum:
		var at: Vector3 = tree["position"]
		check(not world().flora_layer.is_drawn(at), "The living %s is hidden" % (tree["def"] as FloraDef).id)
		var tall := FloraMeshes.build(tree["def"]).get_aabb().end.y * float(tree["scale"])
		cam.global_position = at + Vector3(0.25, 0.45, 1.0).normalized() * tall * 1.25
		cam.look_at(at + Vector3.UP * tall * 0.45)
		await wait_seconds(0.4)
		await screenshot(String((tree["def"] as FloraDef).id))


## Breathes at `tree` from the ground, aimed `high` m up its trunk, until it
## burns; then lets it burn down. Returns the breaths it took.
func _burn(tree: Dictionary, high: float) -> int:
	var d := dragon()
	var field := session().fires.field
	var def: FloraDef = tree["def"]
	var base: Vector3 = tree["position"]
	await stand_facing(base, 8.0 + DragonClimb.TRUNK_RADIUS * float(tree["scale"]))
	aim_at(base + Vector3.UP * high)
	var n := 0
	while not field.is_burning(tree["key"]) and n < MOST_BREATHS:
		d.vitals.energy.value = d.vitals.energy.max_value
		await breathe(1.0)
		n += 1
	check(field.is_burning(tree["key"]), "The %s catches fire (%d breaths)" % [def.id, n])
	_end_fires(session().server_seconds())
	await wait_seconds(1.5)
	check(field.burnt.has(tree["key"]), "The %s burnt down" % def.id)
	return n


func _end_fires(now: float) -> void:
	for f: FireSpot in session().fires.field.fires.values():
		f.ends = minf(f.ends, now + 0.5)
