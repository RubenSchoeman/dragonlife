extends AbilityScenario
## Phase 31 part b, task 3: the hybrids' abilities change the world. Steam
## breath leaves a steam cloud (puts a fire out, hides the dragon in it);
## magma spit leaves a lava pool that sets the tree next to it alight (and
## a steam cloud on the sea); a lightning bolt sets the ground and the
## nearest tree burning; hail breath frosts the land; mud spit leaves a mud
## pool no fire catches in; a crystal shot leaves shards that slow. With a
## renderer: pictures of each. See docs/design/kin.md, "Part b".
const TAGS := ["visual", "world"]


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var d := dragon()
	var s := session()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true  # animals stand still

	await _steam(s)
	await _hail(s)
	await _mud(s)
	await _crystal(s)
	var tree := _find_tree()
	check(not tree.is_empty(), "A tree in the forest")
	if tree.is_empty():
		return
	await _magma(s, tree)
	await _lightning(s, tree)
	DebugConsole.execute("hybrid %s" % String(d.def.element if d.def.element != &"" else d.def.id))


## Steam breath at a fire: a steam cloud lies there, the fire is out, and
## a dragon standing in it is hidden.
func _steam(s: Session) -> void:
	var d := dragon()
	_clear(s)
	var said := DebugConsole.execute("hybrid fire water")
	check(d.ability.id == &"steam_breath", "`hybrid fire water`: steam breath (%s)" % said)
	var at := ahead(6.0)
	var fire := s.fires.light_at(at, false)
	check(fire != null, "A fire burns ahead")
	d.vitals.energy.fill()
	aim_at(at)
	await breathe(1.0)
	var steam := _spots(s.patches.field, &"steam")
	note("steam_patches", steam.size())
	check(not steam.is_empty(), "The breath leaves a steam cloud (%s)" % s.patches.field.describe())
	check(fire == null or not s.fires.field.fires.has(fire.id), "and puts the fire out")
	if steam.is_empty():
		return
	var spot: PatchSpot = steam[0]
	check(s.patches.hides(spot.position), "Something standing in it is hidden")
	check(not s.patches.hides(spot.position + Vector3(spot.def.radius + 4.0, 0.0, 0.0)), "beside it is not")
	if not is_headless():
		await look_from_side()
		await wait_seconds(0.8)
		await screenshot("steam")


## Hail breath frosts the land.
func _hail(s: Session) -> void:
	var d := dragon()
	_clear(s)
	var said := DebugConsole.execute("hybrid ice water")
	check(d.ability.id == &"hail_breath", "`hybrid ice water`: hail breath (%s)" % said)
	d.vitals.energy.fill()
	aim_at(ahead(6.0))
	await breathe(1.0)
	var frost := _spots(s.patches.field, &"frost")
	note("hail_frost", frost.size())
	check(not frost.is_empty(), "Hail frosts the land (%s)" % s.patches.field.describe())


## A mud shot at the ground leaves a mud pool: it slows and no fire catches in it.
func _mud(s: Session) -> void:
	var d := dragon()
	_clear(s)
	var said := DebugConsole.execute("hybrid earth water")
	check(d.ability.id == &"mud_spit", "`hybrid earth water`: mud spit (%s)" % said)
	await _shoot_at(ahead(9.0))
	var mud := _spots(s.patches.field, &"mud")
	note("mud_patches", mud.size())
	check(not mud.is_empty(), "The shot leaves a mud pool (landing %s; %s)" % [str(s.abilities.last_landing), s.patches.field.describe()])
	if mud.is_empty():
		return
	var spot: PatchSpot = mud[0]
	check(s.patches.field.slow_at(spot.position + Vector3.UP * 0.3) < 1.0, "It slows")
	check(s.fires.light_at(spot.position, false) == null, "No fire catches in it")
	if not is_headless():
		await look_from_side()
		await wait_seconds(0.8)
		await screenshot("mud")


## A crystal shot leaves crystal shards that slow and nick.
func _crystal(s: Session) -> void:
	var d := dragon()
	_clear(s)
	var said := DebugConsole.execute("hybrid earth ice")
	check(d.ability.id == &"crystal_shot", "`hybrid earth ice`: crystal shot (%s)" % said)
	await _shoot_at(ahead(9.0))
	var shards := _spots(s.patches.field, &"crystal")
	note("crystal_patches", shards.size())
	check(not shards.is_empty(), "The shot leaves crystal shards (%s)" % s.patches.field.describe())
	if shards.is_empty():
		return
	var spot: PatchSpot = shards[0]
	var at := spot.position + Vector3.UP * 0.3
	check(s.patches.field.slow_at(at) < 1.0 and s.patches.field.at(at)[0].def.damage_per_second > 0.0, "They slow and hurt")
	if not is_headless():
		await wait_seconds(0.5)
		check(int(s.patches.view.counts.get(&"shards", 0)) >= PatchView.SHARDS, "Shards are drawn (%s)" % [s.patches.view.counts])
		await look_from_side()
		await wait_seconds(0.8)
		await screenshot("crystal")


## A magma shot by a tree: a lava pool that sets the tree alight; magma on
## the sea leaves steam.
func _magma(s: Session, tree: Dictionary) -> void:
	var d := dragon()
	_clear(s)
	var foot: Vector3 = tree["position"]
	check(await stand_facing(foot, 11.0), "The dragon stands by a tree")
	var said := DebugConsole.execute("hybrid earth fire")
	check(d.ability.id == &"magma_spit", "`hybrid earth fire`: magma spit (%s)" % said)
	var lit_before := int(s.patches.field.stats.get("plants_lit", 0))
	await _shoot_at(_ground(foot + Vector3(-1.5, 0.0, 3.0)))
	var lava := _spots(s.patches.field, &"lava")
	note("lava_patches", lava.size())
	check(not lava.is_empty(), "The shot leaves a lava pool (landing %s; %s)" % [str(s.abilities.last_landing), s.patches.field.describe()])
	var lit := int(s.patches.field.stats.get("plants_lit", 0)) - lit_before
	note("lava_lit", lit)
	check(lit >= 1, "and sets plants round it alight (%s)" % s.fires.field.describe())
	check(s.fires.field.is_burning(tree["key"]), "the tree among them (%s)" % s.fires.field.describe())
	if not is_headless():
		await _look_at(foot)
		await screenshot("lava")
	# (Away from the tree: steam would put its fire out.)
	var steam := s.patches.lay_for(d.ability, [_ground(foot + Vector3(40.0, 0.0, 0.0)), true], d.net_id)
	check(steam != null and steam.def.id == &"steam", "Magma on water leaves steam")


## A lightning bolt at the ground by a tree: the ground and the tree burn.
func _lightning(s: Session, tree: Dictionary) -> void:
	var d := dragon()
	_clear(s)
	var foot: Vector3 = tree["position"]
	check(await stand_facing(foot, 12.0), "The dragon stands by the tree")
	var said := DebugConsole.execute("hybrid fire ice")
	check(d.ability.id == &"lightning_bolt", "`hybrid fire ice`: lightning (%s)" % said)
	var before := int(s.fires.field.stats.get("strikes", 0))
	await _shoot_at(_ground(foot + Vector3(0.0, 0.0, 4.0)))
	note("strike", "%s; landing %s" % [s.fires.field.describe(), str(s.abilities.last_landing)])
	check(int(s.fires.field.stats.get("strikes", 0)) == before + 1, "The bolt strikes the ground")
	check(int(s.fires.field.stats.get("struck_fires", 0)) >= 1, "and lights fires")
	check(s.fires.field.is_burning(tree["key"]), "the nearest tree burns")
	if not is_headless():
		await _look_at(foot)
		await screenshot("lightning")
	DebugConsole.execute("fire clear")


func _clear(s: Session) -> void:
	s.patches.field.clear()
	s.fires.field.clear()


## Shoots the dragon's shot at `target` and waits for it to come down.
func _shoot_at(target: Vector3) -> void:
	var d := dragon()
	var abilities := session().abilities
	d.vitals.energy.fill()
	aim_at(target)
	await wait_seconds(1.0)  # past the last shot's cooldown
	aim_at(target)
	var landings := abilities.landings
	d.input.ability = true
	await wait_physics_frames(2)
	d.input.ability = false
	var waited := 0.0
	while abilities.landings == landings and waited < 6.0:
		await wait_physics_frames(6)
		waited += 0.1
	await wait_physics_frames(4)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world().shape.height_at(p.x, p.z), p.z)


## The free camera looks down on `foot` from beside the dragon.
func _look_at(foot: Vector3) -> void:
	var cam := camera()
	cam.global_position = foot + Vector3(6.0, 14.0, 13.0)
	cam.aim_at(foot)
	await wait_seconds(1.5)


## Patches of kind `id` lying now.
func _spots(field: PatchField, id: StringName) -> Array:
	return field.patches.values().filter(func(p: PatchSpot) -> bool: return p.def.id == id)


## A climbable tree in the nearest forest, or {}.
func _find_tree() -> Dictionary:
	var w := world()
	var d := dragon()
	var area := w.biomes.find(w.shape, &"forest", Vector2(d.global_position.x, d.global_position.z))
	if area == Vector2.INF:
		return {}
	for ring in 30:
		for p in TerrainShape._ring_points(ring):
			var at := area + Vector2(p) * 16.0
			var ground := Vector3(at.x, w.shape.height_at(at.x, at.y), at.y)
			for plant in session().fires.plants_near(ground, 10.0):
				if (plant["def"] as FloraDef).climbable and w.shape.height_at(at.x, at.y) > TerrainShape.SEA_LEVEL + 2.0:
					return plant
	return {}
