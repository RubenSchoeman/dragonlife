extends GutTest
## Phase 17 task 1: humans' and siege engines' missiles (arrow, catapult
## stone): content, the non-dragon owner's rules, the low-arc aim, the
## arrow mesh. See docs/design/siege.md.


func _ab(id: StringName) -> AbilityDef:
	return AbilityDef.load_by_id(id)


func test_missile_content() -> void:
	assert_eq(ContentRegistry.problems().size(), 0, "\n".join(ContentRegistry.problems()))
	var arrow := _ab(&"arrow")
	var stone := _ab(&"catapult_stone")
	assert_not_null(arrow)
	assert_not_null(stone)
	assert_eq(arrow.shooter, &"human")
	assert_eq(arrow.shape, &"arrow")
	assert_eq(stone.shooter, &"siege")
	assert_eq(stone.shape, &"rock")
	assert_false(arrow.is_breath())
	assert_gt(stone.damage, arrow.damage * 5.0, "a stone hurts far more than an arrow")
	assert_gt(stone.splash_radius, 0.0, "a stone splashes")
	assert_gt(arrow.speed, stone.speed, "an arrow is faster")
	assert_gt(stone.cooldown, arrow.cooldown, "a catapult throws more slowly")
	var archer := ContentRegistry.get_def("humans", &"archer") as HumanDef
	assert_eq(archer.missile, &"arrow", "the archer shoots arrows")
	assert_eq((ContentRegistry.get_def("humans", &"footman") as HumanDef).missile, &"", "a footman has none")
	for d: DragonDef in ContentRegistry.all("dragons"):
		if d.ability != &"":
			assert_eq(_ab(d.ability).shooter, &"dragon", "%s's ability is a dragon's" % d.id)


func test_only_a_dragons_shot_craters() -> void:
	var spit := _ab(&"rock_spit")
	assert_true(AbilityRules.makes_crater(spit, true))
	assert_false(AbilityRules.makes_crater(spit, false), "rock spit fired by no dragon knocks no crater")
	var stone := _ab(&"catapult_stone").duplicate() as AbilityDef
	stone.crater_radius = 2.0
	assert_false(AbilityRules.makes_crater(stone, false), "a stone never craters, whatever its def says")
	assert_false(AbilityRules.makes_crater(_ab(&"arrow"), true), "no crater radius, no crater")


func test_projectile_owner() -> void:
	var p := Projectile.new()
	p.creature_id = 12
	assert_false(p.by_dragon())
	p.owner_id = 3
	assert_true(p.by_dragon())


func test_shot_peers() -> void:
	var peers := {2: Vector3(100, 0, 0), 3: Vector3(1000, 0, 0), 4: Vector3(0, 590, 0)}
	var near := AbilityRules.shot_peers(Vector3.ZERO, peers, false, 600.0)
	near.sort()
	assert_eq(near, [2, 4] as Array[int], "a human's shot goes to the near peers")
	var all := AbilityRules.shot_peers(Vector3.ZERO, peers, true, 600.0)
	all.sort()
	assert_eq(all, [2, 3, 4] as Array[int], "a dragon's to everyone")


## Flies a shot with the game's step until it falls below `y`; returns where.
func _fly_to(ab: AbilityDef, from: Vector3, vel: Vector3, y: float) -> Vector3:
	var pos := from
	var v := vel
	for i in 60 * 20:
		var step := AbilityRules.projectile_step(ab, pos, v, 1.0 / 60.0)
		if step[0].y < y and step[1].y < 0.0:
			return step[0]
		pos = step[0]
		v = step[1]
	return pos


func test_lob_velocity_comes_down_on_the_target() -> void:
	for id: StringName in [&"arrow", &"catapult_stone"]:
		var ab := _ab(id)
		for to: Vector3 in [Vector3(40, 0, 10), Vector3(-80, 12, 30), Vector3(5, -8, -100)]:
			var from := Vector3(1, 2, 3)
			var target := from + to
			var v := AbilityRules.lob_velocity(ab, from, target)
			assert_almost_eq(v.length(), ab.speed, 0.01, "%s leaves at its speed" % id)
			var down := _fly_to(ab, from, v, target.y)
			assert_lt(Vector2(down.x, down.z).distance_to(Vector2(target.x, target.z)), 1.5,
					"%s from %s comes down on %s (%s)" % [id, from, target, down])
	# Out of reach: the farthest shot, 45° up, toward it.
	var stone := _ab(&"catapult_stone")
	var far := AbilityRules.lob_velocity(stone, Vector3.ZERO, Vector3(1000, 0, 0))
	assert_almost_eq(far.normalized().y, sin(PI / 4.0), 0.01)
	assert_gt(far.x, 0.0)


func test_arrow_mesh_points_along_its_flight() -> void:
	var arrow := _ab(&"arrow")
	var mesh := AbilityView.arrow_mesh(arrow)
	var box := mesh.get_aabb()
	assert_almost_eq(box.size.z, arrow.particle_size * 10.0, 0.01, "as long as 10 × particle_size")
	assert_lt(box.size.x, box.size.z * 0.3, "thin")
	# The point is at −z: the basis turns −z onto the velocity.
	var v := Vector3(3, 4, 0)
	var b := AbilityView.arrow_basis(v)
	assert_almost_eq((b * Vector3.FORWARD).distance_to(v.normalized()), 0.0, 0.001)
	assert_almost_eq((AbilityView.arrow_basis(Vector3.DOWN * 5.0) * Vector3.FORWARD).distance_to(Vector3.DOWN), 0.0, 0.001, "straight down too")


func test_a_touch_hurts_what_it_touched() -> void:
	var arrow := _ab(&"arrow")
	var reach := arrow.particle_size + AbilityRules.SHOT_SLACK
	var target := Vector3(0, 0, 1.0 + reach * 0.9)
	assert_true(AbilityRules.shot_hits(arrow, Vector3.ZERO, target, 1.0), "it touches")
	assert_true(AbilityRules.in_splash(arrow, Vector3.ZERO, target, 1.0, true), "so it hurts")
	assert_false(AbilityRules.in_splash(arrow, Vector3.ZERO, target, 1.0, false), "on the ground, no splash, no hurt")
	assert_eq(AbilityRules.splash_reach(_ab(&"catapult_stone"), true), 3.0, "a splash bigger than a touch stays")
