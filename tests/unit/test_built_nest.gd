extends GutTest
## BuiltNest: the record of a nest a player built, as saved and as sent.
## See docs/design/nesting.md.

const DIR := "user://test_saves/nests"


func _nest() -> BuiltNest:
	var n := BuiltNest.new()
	n.id = 7
	n.owner = "Ann"
	n.species = &"earth"
	n.position = Vector3(12.5, -3.25, 400.0)
	n.yaw = 1.5
	n.quality = 0.75
	n.founded_day = 12.34
	n.materials = {"horn": 2}
	n.mate = {"species": "earth", "health": 80.5, "seed": 12345, "cell": [2, -3], "since_day": 12.5}
	n.young = [{"id": 3, "species": "earth", "age": 0.05, "health": -1.0, "hunger": 0.0, "warmth": 0.6, "seed": 99, "laid_day": 12.4},
			{"id": 4, "species": "earth", "age": 1.5, "health": 4.5, "hunger": 0.25, "warmth": 1.0, "seed": 100, "laid_day": 11.0}]
	n.next_young = 5
	n.clutch_day = 11.0
	n.clutch_laid = 2
	n.raised = 1
	return n


func _same(a: BuiltNest, b: BuiltNest) -> void:
	assert_eq(b.id, a.id)
	assert_eq(b.owner, a.owner)
	assert_eq(b.partner, a.partner)
	assert_eq(b.species, a.species)
	assert_eq(b.position, a.position)
	assert_almost_eq(b.yaw, a.yaw, 0.0001)
	assert_almost_eq(b.quality, a.quality, 0.0001)
	assert_almost_eq(b.founded_day, a.founded_day, 0.0001)
	assert_eq(b.materials, a.materials)
	assert_eq(b.has_mate(), a.has_mate())
	assert_eq(b.young.size(), a.young.size())
	for i in a.young.size():
		assert_eq(int(b.young[i]["id"]), int(a.young[i]["id"]))
		assert_almost_eq(float(b.young[i]["age"]), float(a.young[i]["age"]), 0.0001)
		assert_almost_eq(float(b.young[i]["warmth"]), float(a.young[i]["warmth"]), 0.0001)
		assert_almost_eq(float(b.young[i]["hunger"]), float(a.young[i]["hunger"]), 0.0001)
	assert_eq(b.next_young, a.next_young)
	assert_almost_eq(b.clutch_day, a.clutch_day, 0.0001)
	assert_eq(b.clutch_laid, a.clutch_laid)
	assert_eq(b.raised, a.raised)
	if a.has_mate():
		assert_eq(str(b.mate["species"]), str(a.mate["species"]))
		assert_almost_eq(float(b.mate["health"]), float(a.mate["health"]), 0.001)
		assert_eq(int(b.mate["seed"]), int(a.mate["seed"]))
		assert_eq(Vector2i(int(b.mate["cell"][0]), int(b.mate["cell"][1])), Vector2i(int(a.mate["cell"][0]), int(a.mate["cell"][1])))


func test_dict_round_trip_through_json() -> void:
	var n := _nest()
	var parsed: Variant = JSON.parse_string(JSON.stringify(n.to_dict()))
	_same(n, BuiltNest.from_dict(parsed))


func test_record_round_trip() -> void:
	var n := _nest()
	_same(n, BuiltNest.from_record(n.to_record()))


func test_a_nest_without_a_mate() -> void:
	var n := _nest()
	n.mate = {}
	var parsed: Variant = JSON.parse_string(JSON.stringify(n.to_dict()))
	assert_false(BuiltNest.from_dict(parsed).has_mate())
	assert_false(BuiltNest.from_record(n.to_record()).has_mate())
	# A record from before the mate (eight fields) is still a nest.
	var old := n.to_record().slice(0, 8)
	assert_not_null(BuiltNest.from_record(old))


func test_bad_data_gives_no_nest() -> void:
	assert_null(BuiltNest.from_dict({}))
	assert_null(BuiltNest.from_dict({"id": 1, "species": "fire", "position": [1, 2]}))
	assert_null(BuiltNest.from_dict({"id": 0, "species": "fire", "position": [1, 2, 3]}))
	assert_null(BuiltNest.from_record([1, "Ann"]))
	assert_null(BuiltNest.from_record(["x", "Ann", "fire", Vector3.ZERO, 0.0, 1.0, 0.0, {}]))


func test_the_service_saves_and_loads_its_nests() -> void:
	var service := NestService.new()
	var n := _nest()
	service.nests[n.id] = n
	service._next_id = 8
	var saved := service.to_save()
	var other := NestService.new()
	other.from_save(JSON.parse_string(JSON.stringify(saved)))
	assert_eq(other.nests.size(), 1)
	_same(n, other.nests[7])
	assert_eq(other._next_id, 8)
	assert_eq(other.nest_of("Ann").id, 7)
	assert_null(other.nest_of("Bob"))
	# A next id that is too low is put right.
	other.from_save({"next_id": 1, "nests": [n.to_dict(), "rubbish"]})
	assert_eq(other.nests.size(), 1)
	assert_eq(other._next_id, 8)
	service.free()
	other.free()


func test_nests_are_in_the_world_save_and_old_saves_have_none() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for old in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(old))
	var s := WorldSave.new(DIR)
	s.nests = {"next_id": 8, "nests": [_nest().to_dict()]}
	assert_eq(s.write(), OK)
	var r := WorldSave.read(DIR)
	assert_false(r.has("error"), str(r.get("error")))
	var back: WorldSave = r["save"]
	assert_eq(int(back.nests["next_id"]), 8)
	assert_eq((back.nests["nests"] as Array).size(), 1)
	_same(_nest(), BuiltNest.from_dict(back.nests["nests"][0]))
	assert_string_contains(back.describe(), "1 nests")
	# A save from before Phase 10: no nests.json.
	DirAccess.remove_absolute(DIR.path_join("nests.json"))
	r = WorldSave.read(DIR)
	assert_false(r.has("error"), str(r.get("error")))
	assert_eq((r["save"].nests["nests"] as Array).size(), 0)
	# One from a newer game is refused.
	var f := FileAccess.open(DIR.path_join("nests.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"format": SaveMigrations.current("nests") + 1, "nests": []}))
	f.close()
	assert_true(WorldSave.read(DIR).has("error"))
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(file))


func test_young_are_counted_by_stage() -> void:
	var n := _nest()
	assert_eq(n.egg_count(), 1, "one of the two is still an egg")
	assert_eq(n.describe_young(), "1 egg, 1 hatchling")
	assert_eq(int(n.young_by_id(4)["seed"]), 100)
	assert_true(n.young_by_id(9).is_empty())


func test_a_nest_shared_by_a_pair() -> void:
	var n := _nest()
	n.mate = {}
	assert_false(n.has_partner())
	assert_eq(n.owners(), PackedStringArray(["Ann"]))
	n.partner = "Bob"
	assert_true(n.has_partner())
	assert_true(n.belongs_to("Ann") and n.belongs_to("Bob"))
	assert_false(n.belongs_to("Cid") or n.belongs_to(""))
	assert_eq(n.owners(), PackedStringArray(["Ann", "Bob"]))
	assert_eq(n.other_of("Ann"), "Bob")
	assert_eq(n.other_of("Bob"), "Ann")
	assert_eq(n.other_of("Cid"), "")
	_same(n, BuiltNest.from_dict(JSON.parse_string(JSON.stringify(n.to_dict()))))
	_same(n, BuiltNest.from_record(n.to_record()))
	# A record from before pairs (13 fields) has no partner.
	assert_false(BuiltNest.from_record(n.to_record().slice(0, 13)).has_partner())
	var service := NestService.new()
	service.nests[n.id] = n
	assert_eq(service.nest_of("Bob"), n, "the partner's nest is the shared one")
	assert_true(service.same_family("Ann", "Bob"))
	assert_true(service.same_family("Bob", "Ann"))
	assert_false(service.same_family("Ann", "Cid"))
	assert_false(service.same_family("", ""))
