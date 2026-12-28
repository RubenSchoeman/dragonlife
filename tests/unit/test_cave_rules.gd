extends GutTest
## CaveRules: how far in a cave a point is, sky rays, the dragons' glow.


func test_level() -> void:
	assert_eq(CaveRules.level(0.0, 1.0, 0.0), 0.0, "on the surface")
	assert_almost_eq(CaveRules.level(40.0, 0.1, 0.0), 1.0, 0.001, "deep in a big cavern: walls out of reach, no sky")
	assert_eq(CaveRules.level(40.0, 0.1, 1.0), 0.0, "deep in an open pit")
	assert_almost_eq(CaveRules.level(3.0, 0.9, 1.0), 1.0, 0.001, "a closed tunnel near the surface")
	assert_lt(CaveRules.level(15.0, 0.1, 0.4), CaveRules.level(15.0, 0.1, 0.0), "some sky = less cave")


func test_sky_open() -> void:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	# Ground at y 0; a closed bubble round the origin 20 m down.
	var bubble := func(p: Vector3) -> float: return 5.0 - p.distance_to(Vector3(0, -20, 0))
	assert_eq(CaveRules.sky_open(bubble, flat, Vector3(0, -20, 0)), 0.0)
	# A shaft straight up from the bubble: only the vertical ray gets out.
	var shaft := func(p: Vector3) -> float:
		return maxf(5.0 - p.distance_to(Vector3(0, -20, 0)), 2.0 - Vector2(p.x, p.z).length()) if p.y < 0.0 else 10.0
	assert_almost_eq(CaveRules.sky_open(shaft, flat, Vector3(0, -20, 0)), 1.0 / CaveRules.sky_directions().size(), 0.001)
	var air := func(_p: Vector3) -> float: return 10.0
	assert_eq(CaveRules.sky_open(air, flat, Vector3(0, 5, 0)), 1.0)


func test_glow() -> void:
	assert_eq(CaveRules.glow(0.0, 0.0), 0.0, "off outside")
	assert_eq(CaveRules.glow(1.0, 50.0), 0.0, "off far away")
	assert_almost_eq(CaveRules.glow(1.0, 5.0), CaveRules.GLOW_ENERGY, 0.001)
	assert_lt(CaveRules.glow(0.5, 5.0), CaveRules.GLOW_ENERGY)


func test_hybrid_glow_mixes_parents() -> void:
	var fire: DragonDef = ContentRegistry.get_def("dragons", &"fire").duplicate()
	var ice: DragonDef = ContentRegistry.get_def("dragons", &"ice")
	var before := fire.glow_color
	HybridRules.tint(fire, [&"fire", &"ice"] as Array[StringName])
	assert_ne(fire.glow_color, before)
	assert_almost_eq(fire.glow_color.b, (before.b + ice.glow_color.b) * 0.5, 0.01)
