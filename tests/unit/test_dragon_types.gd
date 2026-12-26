extends GutTest
## The four species (content/dragons/): each loads, builds a sane model and
## plays differently where docs/design/abilities.md says so.

const SPECIES: Array[StringName] = [&"fire", &"water", &"ice", &"earth"]
const STEP := 1.0 / 60.0


func _def(id: StringName) -> DragonDef:
	return ContentRegistry.get_def("dragons", id) as DragonDef


func test_every_species_exists_with_home_biomes() -> void:
	for id in SPECIES:
		var def := _def(id)
		assert_not_null(def, "%s exists" % id)
		if def == null:
			continue
		assert_gt(def.home_biomes.size(), 0, "%s has home biomes" % id)
		for biome in def.home_biomes:
			assert_true(ContentRegistry.has("biomes", biome), "%s: biome %s exists" % [id, biome])


func test_every_species_builds_a_sane_model() -> void:
	for id in SPECIES:
		var def := _def(id)
		var rig := DragonRig.new(def)
		var arrays := DragonMeshBuilder.build_arrays(rig, def)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		assert_eq(verts.size() % 3, 0, id)
		var parts := DragonMeshBuilder.build_parts(rig, def, {}, true)
		assert_lt(int(parts["plain_vertices"]) / 3 + DragonMeshBuilder.scale_triangles(parts), 950, "%s triangles drawn near" % id)
		assert_eq(DragonMeshBuilder.open_edges(arrays, DragonMeshBuilder.leg_bones(rig), parts["plain_vertices"]), 0, "%s legs closed" % id)
		assert_gt(DragonMeshBuilder.scale_triangles(parts), 100, "%s has scales" % id)
		var box := AABB(verts[0], Vector3.ZERO)
		for v in verts:
			box = box.expand(v)
		assert_between(box.size.z, 7.0, 12.5, "%s nose to tail" % id)
		assert_between(box.size.x, 10.0, 17.0, "%s wingspan" % id)
		assert_between(box.position.y, -0.08, 0.1, "%s feet on the ground" % id)
		assert_almost_eq(box.get_center().x, 0.0, 0.001, "%s symmetric" % id)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var bad := 0
		for i in range(0, bones.size(), 4):
			if bones[i] < 1 or bones[i] >= rig.bone_count():
				bad += 1
		assert_eq(bad, 0, "%s bones valid" % id)


func test_species_look_different() -> void:
	var colors := {}
	var tips := {}
	for id in SPECIES:
		colors[_def(id).color_body] = true
		tips[_def(id).tail_tip] = true
	assert_eq(colors.size(), SPECIES.size(), "body colours all differ")
	assert_eq(tips.size(), SPECIES.size(), "tail tips all differ")
	var plain := DragonDef.new()
	plain.tail_tip = &"none"
	plain.ridge_height = 0.0
	plain.horn_length = 0.0
	var plain_tris := (DragonMeshBuilder.build_arrays(DragonRig.new(plain), plain)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var fire_tris := (DragonMeshBuilder.build_arrays(DragonRig.new(_def(&"fire")), _def(&"fire"))[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	assert_lt(plain_tris, fire_tris, "horns, ridge and tail tip add triangles")


func test_water_swims_fastest_and_earth_slowest() -> void:
	var speeds := {}
	for id in SPECIES:
		speeds[id] = _swim_speed(_def(id))
	assert_gt(speeds[&"water"], speeds[&"fire"] * 1.5, "water swims much faster")
	assert_lt(speeds[&"earth"], speeds[&"fire"], "earth swims slower")


func test_ice_glides_furthest_and_earth_flies_slowest() -> void:
	var fire := _def(&"fire")
	var ice := _def(&"ice")
	var earth := _def(&"earth")
	assert_gt(ice.glide_speed / ice.glide_sink, fire.glide_speed / fire.glide_sink, "ice glide ratio")
	assert_lt(earth.glide_speed / earth.glide_sink, fire.glide_speed / fire.glide_sink, "earth glide ratio")
	assert_lt(earth.flap_sprint_speed, fire.flap_sprint_speed)
	assert_lt(MoveCheck.fastest_speed(earth), MoveCheck.fastest_speed(fire) + 0.01, "server speed limit follows the def")


func test_earth_is_the_fighter_and_digger() -> void:
	var fire := _def(&"fire")
	var earth := _def(&"earth")
	assert_gt(earth.max_health, fire.max_health)
	assert_gt(earth.bite_damage, fire.bite_damage)
	assert_gt(earth.claw_damage, fire.claw_damage)
	assert_gt(earth.carry_capacity, fire.carry_capacity)
	assert_gt(earth.dig_rate * pow(earth.dig_radius, 3.0), fire.dig_rate * pow(fire.dig_radius, 3.0) * 1.5, "earth digs much faster")


func test_vitals_follow_the_species() -> void:
	var water := Vitals.new(_def(&"water"))
	var fire := Vitals.new(_def(&"fire"))
	var ice := Vitals.new(_def(&"ice"))
	assert_lt(_def(&"water").water_drain, _def(&"fire").water_drain, "water dragons thirst slower")
	assert_eq(ice.stamina.max_value, 120.0)
	assert_eq(fire.health.max_value, 100.0)
	assert_eq(water.health.max_value, 100.0)


## Top forward speed while sprint-swimming at the surface.
func _swim_speed(def: DragonDef) -> float:
	var motion := DragonMotion.new(def)
	var input := DragonInput.new()
	input.move = Vector2(0.0, 1.0)
	input.sprint = true
	var depth := def.float_depth
	for i in int(8.0 / STEP):
		motion.step(input, false, depth, STEP)
		depth -= motion.velocity.y * STEP
	return motion.horizontal_speed()
