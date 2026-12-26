extends GutTest
## Dragon parts: PartRules, the part item records and the save step.

var fire := DragonDef.load_by_id(&"fire")
var body_at := Vector3(100.0, 20.0, -50.0)


func _mouth_at(shape: StringName, index: int = 0, yaw: float = 0.7, size: float = 1.0) -> Vector3:
	return PartRules.world_point(fire, PartRules.places(fire, shape)[index], body_at, yaw, size)


func test_a_whole_body_holds_its_species_parts() -> void:
	var whole := PartRules.whole(fire)
	assert_eq(whole, {&"horn": 2, &"claw": 4, &"scale": 6})
	assert_eq(PartRules.count(whole), 12)


func test_unknown_parts_and_horns_of_the_hornless_are_left_out() -> void:
	var def := DragonDef.new()
	def.parts = {&"horn": 2, &"claw": 0, &"feather": 3, &"scale": 1}
	def.horn_length = 0.0
	assert_eq(PartRules.whole(def), {&"scale": 1})


func test_every_species_names_known_parts() -> void:
	for id in ContentRegistry.ids("dragons"):
		var def := DragonDef.load_by_id(StringName(id))
		assert_gt(PartRules.count(PartRules.whole(def)), 0, "%s holds parts" % id)
		assert_eq(PartRules.whole(def).size(), def.parts.size(), "%s: every part is known" % id)
	assert_eq(ContentRegistry.problems().size(), 0)


func test_the_dead_body_lies_on_the_ground() -> void:
	for shape in PartDef.SHAPES:
		for p in PartRules.places(fire, shape):
			var q := PartRules.lying(fire, p)
			assert_between(q.y, -0.3, fire.body_radius * 2.5, "%s lies low" % shape)
	# The legs stick out to one side, the back to the other.
	var toe := PartRules.lying(fire, PartRules.places(fire, &"claw")[0])
	assert_gt(toe.x, fire.leg_length * 0.5)


func test_the_mouth_decides_the_part() -> void:
	var whole := PartRules.whole(fire)
	assert_eq(PartRules.part_at(fire, whole, body_at, 0.7, 1.0, _mouth_at(&"horn")), &"horn")
	assert_eq(PartRules.part_at(fire, whole, body_at, 0.7, 1.0, _mouth_at(&"scale")), &"scale")
	for i in 4:
		assert_eq(PartRules.part_at(fire, whole, body_at, 0.7, 1.0, _mouth_at(&"claw", i)), &"claw")
	assert_eq(PartRules.part_at(fire, whole, body_at, 2.0, 0.4, _mouth_at(&"horn", 0, 2.0, 0.4)), &"horn", "a small body turned another way")


func test_a_kind_that_is_gone_gives_the_next_nearest() -> void:
	var left := {&"horn": 0, &"claw": 4, &"scale": 6}
	var got := PartRules.part_at(fire, left, body_at, 0.7, 1.0, _mouth_at(&"horn"))
	assert_ne(got, &"horn")
	assert_ne(got, &"")
	assert_eq(PartRules.part_at(fire, {&"horn": 0, &"claw": 0, &"scale": 0}, body_at, 0.7, 1.0, _mouth_at(&"horn")), &"")
	assert_eq(PartRules.part_at(fire, {}, body_at, 0.7, 1.0, _mouth_at(&"horn")), &"")


func test_missing_counts_by_shape() -> void:
	assert_eq(PartRules.missing(fire, PartRules.whole(fire)), {})
	assert_eq(PartRules.missing(fire, {&"horn": 1, &"claw": 4, &"scale": 2}), {&"horn": 1, &"scale": 4})
	assert_eq(PartRules.missing(fire, {}), {&"horn": 2, &"claw": 4, &"scale": 6}, "an old body has nothing left")


func test_a_part_weighs_by_the_dragon_it_came_from() -> void:
	var horn := PartDef.load_by_id(&"horn")
	assert_almost_eq(PartRules.mass(horn, 1.0), horn.mass, 0.001)
	assert_almost_eq(PartRules.mass(horn, 0.5), horn.mass / 8.0, 0.001)
	var item := FoodItem.new(1, null, Vector3.ZERO)
	item.part = &"horn"
	item.part_of = &"fire"
	item.scale = 0.5
	assert_almost_eq(item.mass(), horn.mass / 8.0, 0.001)
	assert_true(item.is_part())
	assert_false(item.is_corpse())
	assert_eq(item.total_food(), 0.0)
	assert_eq(item.label(), "fire horn")
	assert_false(item.is_rotten(1e9), "parts do not rot")


func test_a_loose_part_is_saved_and_sent() -> void:
	var item := FoodItem.new(7, null, Vector3(1.0, 2.0, 3.0))
	item.part = &"claw"
	item.part_of = &"ice"
	item.scale = 0.6
	item.yaw = 1.25
	item.carried_by = 4
	var saved := FoodItem.from_dict(JSON.parse_string(JSON.stringify(item.to_dict())))
	assert_not_null(saved)
	assert_eq(saved.part, &"claw")
	assert_eq(saved.part_of, &"ice")
	assert_null(saved.def)
	assert_almost_eq(saved.scale, 0.6, 0.001)
	assert_almost_eq(saved.yaw, 1.25, 0.001)
	assert_eq(saved.position, Vector3(1.0, 2.0, 3.0))
	var copy := FoodItem.from_record(item.to_record())
	assert_not_null(copy)
	assert_eq(copy.id, 7)
	assert_eq(copy.part, &"claw")
	assert_eq(copy.part_of, &"ice")
	assert_eq(copy.carried_by, 4)
	assert_null(FoodItem.from_dict({"kind": "part", "part": "feather", "dragon": "ice", "position": [0, 0, 0]}), "an unknown part is dropped")
	assert_null(FoodItem.from_dict({"kind": "part", "part": "claw", "dragon": "mud", "position": [0, 0, 0]}), "and one of an unknown species")


func test_a_body_keeps_its_parts_through_save_and_sync() -> void:
	var body := FoodItem.new(3, FoodDef.load_by_id(&"dragon_meat"), Vector3.ZERO)
	body.dragon_type = &"fire"
	body.yaw = 0.5
	body.parts = {&"horn": 1, &"claw": 4, &"scale": 0}
	var saved := FoodItem.from_dict(JSON.parse_string(JSON.stringify(body.to_dict())))
	assert_eq(saved.parts, {&"horn": 1, &"claw": 4}, "kinds that are gone are not kept")
	assert_eq(PartRules.missing(fire, saved.parts), {&"horn": 1, &"scale": 6})
	var copy := FoodItem.from_record(body.to_record())
	assert_eq(int(copy.parts[&"horn"]), 1)
	assert_eq(copy.dragon_type, &"fire")
	# A record from before parts (11 fields) still reads.
	assert_not_null(FoodItem.from_record(body.to_record().slice(0, 11)))


func test_old_bodies_have_no_parts_left() -> void:
	var r := SaveMigrations.upgrade("entities", {"format": 2, "entities": [
			{"kind": "food", "food": "dragon_meat", "dragon": "fire", "position": [0, 0, 0], "left": 1.0, "portions": 9.0, "fauna": "", "scale": 1.0, "rot_at": 0.0},
			{"kind": "food", "food": "meat", "position": [0, 0, 0], "left": 1.0, "portions": 1.0, "fauna": "", "scale": 1.0, "rot_at": 0.0}]})
	assert_eq(r["data"]["format"], 3)
	assert_eq(r["data"]["entities"][0]["parts"], {})
	assert_false((r["data"]["entities"][1] as Dictionary).has("parts"))
	assert_eq(FoodItem.from_dict(r["data"]["entities"][0]).parts, {})


func test_only_food_is_found_for_eating() -> void:
	var items := FoodItems.new()
	var horn := FoodItem.new(1, null, Vector3.ZERO)
	horn.part = &"horn"
	horn.part_of = &"fire"
	items.items[1] = horn
	var meat := FoodItem.new(2, FoodDef.load_by_id(&"meat"), Vector3(1.0, 0.0, 0.0))
	items.items[2] = meat
	assert_eq(items.nearest(Vector3.ZERO, 3.0), horn)
	assert_eq(items.nearest(Vector3.ZERO, 3.0, FoodItems.FOOD), meat)
	assert_eq(items.nearest(Vector3(1.0, 0.0, 0.0), 3.0, FoodItems.PARTS), horn)
	assert_null(items.nearest(Vector3.ZERO, 0.5, FoodItems.FOOD))
	items.free()


func test_a_stripped_body_is_drawn_without_its_parts() -> void:
	var rig := DragonRig.new(fire)
	var whole := (DragonMeshBuilder.build_arrays(rig, fire)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	var no_horns := (DragonMeshBuilder.build_arrays(rig, fire, {&"horn": 2})[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	var no_claws := (DragonMeshBuilder.build_arrays(rig, fire, {&"claw": 4})[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	var bare := (DragonMeshBuilder.build_arrays(rig, fire, {&"scale": 3})[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	assert_eq(whole - no_horns, 8, "two horns of three sides and a base")
	assert_eq(whole - no_claws, 16, "four claws of three sides and a base")
	assert_eq(bare - whole, 12, "three bare patches, two triangles seen from both sides")
	for part_id in ContentRegistry.ids("parts"):
		var mesh := PartMesh.build(PartDef.load_by_id(StringName(part_id)), fire)
		assert_gt(mesh.get_faces().size(), 0, "%s has a shape" % part_id)
