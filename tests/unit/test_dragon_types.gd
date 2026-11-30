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
		assert_lt(verts.size() / 3, 800, "%s triangle count" % id)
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


## Quills, a crown, limb spikes and a burst tail each add spikes, keep the
## model symmetric and follow real bones; quills shrink with a young dragon.
func test_spikes_add_triangles_and_keep_the_model_sane() -> void:
	var plain := DragonDef.new()
	plain.tail_tip = &"none"
	var count := _triangles(plain)
	var steps := {"quill_length": 0.9, "quill_rows": 5, "crown_spikes": 6, "limb_spikes": true, "tail_tip": &"burst"}
	for field: String in steps:
		plain.set(field, steps[field])
		var now := _triangles(plain)
		assert_gt(now, count, "%s adds spikes" % field)
		count = now
	assert_lt(count, 800, "a fully spiked dragon stays under the triangle limit")
	var rig := DragonRig.new(plain)
	var arrays := DragonMeshBuilder.build_arrays(rig, plain)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := AABB(verts[0], Vector3.ZERO)
	for v in verts:
		box = box.expand(v)
	assert_almost_eq(box.get_center().x, 0.0, 0.001, "symmetric")
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	for i in range(0, bones.size(), 4):
		assert_between(bones[i], 1, rig.bone_count() - 1, "bone valid")
		if bones[i] < 1 or bones[i] >= rig.bone_count():
			break
	assert_true(GrowthRules.LENGTHS.has(&"quill_length"), "quills grow with the dragon")


func test_the_splinter_dragon_is_the_spikiest() -> void:
	var splinter := _def(&"splinter")
	assert_not_null(splinter)
	if splinter == null:
		return
	assert_eq(splinter.tail_tip, &"burst")
	for id in SPECIES:
		assert_gt(_triangles(splinter), _triangles(_def(id)), "more spikes than %s" % id)
		assert_ne(splinter.color_body, _def(id).color_body)


## DragonDef.detail 1 (DragonDetailBuilder): the same size on the same rig,
## symmetric, every vertex on real bones with weights that add up to 1, and
## it still leaves out the parts torn off a dead dragon.
func test_the_high_detail_model_is_sane() -> void:
	var low := DragonDef.new()
	var high := DragonDef.new()
	high.detail = 1
	for def: DragonDef in [low, high]:
		def.quill_length = 0.9
		def.quill_rows = 5
		def.crown_spikes = 6
		def.limb_spikes = true
		def.tail_tip = &"burst"
	var rig := DragonRig.new(high)
	var arrays := DragonMeshBuilder.build_arrays(rig, high)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size() % 3, 0)
	assert_gt(verts.size() / 3, _triangles(low) * 4, "much finer than the low-poly model")
	assert_lt(verts.size() / 3, 14000, "triangle limit")
	assert_eq((arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size(), verts.size())
	assert_eq((arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size(), verts.size())
	var box := AABB(verts[0], Vector3.ZERO)
	for v in verts:
		box = box.expand(v)
	var low_verts: PackedVector3Array = DragonMeshBuilder.build_arrays(DragonRig.new(low), low)[Mesh.ARRAY_VERTEX]
	var low_box := AABB(low_verts[0], Vector3.ZERO)
	for v in low_verts:
		low_box = low_box.expand(v)
	assert_almost_eq(box.get_center().x, 0.0, 0.001, "symmetric")
	assert_almost_eq(box.size.z, low_box.size.z, 1.5, "as long as the low-poly model")
	assert_almost_eq(box.size.x, low_box.size.x, 1.0, "the same wingspan")
	assert_between(box.position.y, -0.12, 0.1, "feet on the ground")
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bad := 0
	for i in range(0, bones.size(), 4):
		if bones[i] < 1 or bones[i] >= rig.bone_count() or bones[i + 1] < 1 or bones[i + 1] >= rig.bone_count():
			bad += 1
		elif absf(weights[i] + weights[i + 1] - 1.0) > 0.001 or weights[i] < 0.0 or weights[i + 1] < 0.0:
			bad += 1
	assert_eq(bad, 0, "bones and weights valid")
	var whole := verts.size()
	var torn: PackedVector3Array = DragonMeshBuilder.build_arrays(rig, high, {&"horn": 2, &"claw": 4})[Mesh.ARRAY_VERTEX]
	assert_lt(torn.size(), whole, "torn-off horns and claws are left out")


func _triangles(def: DragonDef) -> int:
	return (DragonMeshBuilder.build_arrays(DragonRig.new(def), def)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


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
